-- Completed-tooltip reconciliation for pricing addons.
-- Only operate on tooltips queued by VPP; never scan unrelated item tooltips.
VendorPricePlus = VendorPricePlus or {}
local VP = VendorPricePlus
local Compat = VP.Compat

local function PlainText(label)
    if Compat.CanAccessValue(label) and type(label) == "string" then
        return label:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):match("^%s*(.-)%s*$")
    end
end

local function GetRow(tt, index)
    local name = tt:GetName()
    if not name then return end
    local left = _G[name .. "TextLeft" .. index]
    local right = _G[name .. "TextRight" .. index]
    local label = left and PlainText(left:GetText())
    if label then
        return { label = label, left = left, right = right, index = index }
    end
end

local function GetPriceLabels()
    -- Auctionator localizes its labels. Keep English VPP labels valid too.
    local apply = Auctionator and Auctionator.Locales and Auctionator.Locales.Apply
    if type(apply) == "function" then
        return apply("VENDOR"), apply("AUCTION")
    end
    return "Vendor", "Auction"
end

local function IsUnitVendor(label, vendorLabel)
    return label == "Vendor" or label == "Vendor:" or label == vendorLabel
end

local function IsStackVendor(label, vendorLabel)
    local prefix, count = label:match("^(.-)%s*[xX](%d+)$")
    return count ~= nil and (prefix == "Vendor" or prefix == vendorLabel)
end

function VP:QueuePriceReconciliation(tt, context, count, stackPrice, legacy)
    if not tt then return end
    tt.__VendorPricePlusReconcile = {
        context = context,
        count = count,
        stackPrice = stackPrice,
        legacy = legacy,
        passes = 0,
    }
end

local function FormatMoney(amount)
    local gold = math.floor(amount / 10000)
    local silver = math.floor(amount % 10000 / 100)
    local copper = amount % 100
    local money = ""
    if gold > 0 then money = money .. gold .. " |TInterface\\MoneyFrame\\UI-GoldIcon:12:12:0:0|t " end
    if silver > 0 or gold > 0 then money = money .. silver .. " |TInterface\\MoneyFrame\\UI-SilverIcon:12:12:0:0|t " end
    money = money .. copper .. " |TInterface\\MoneyFrame\\UI-CopperIcon:12:12:0:0|t"
    return money
end

local function StackLine(pending)
    if not Compat.CanAccessNumber(pending.count) or pending.count < 2
        or not Compat.CanAccessNumber(pending.stackPrice) or pending.stackPrice <= 0 then
        return
    end
    local label = NORMAL_FONT_COLOR:WrapTextInColorCode("Vendor |cff88ccffx" .. pending.count .. "|r")
    return label, FormatMoney(pending.stackPrice)
end

local function AddStack(tt, pending)
    local label, money = StackLine(pending)
    if not label or pending.stackAdded then return end
    tt:AddDoubleLine(label, money, 1, 1, 1, 1, 1, 1)
    pending.stackAdded = true
end

-- Auctionator's AddVendorTip appends a plain double line, then its caller
-- adds Auction, mean, age, etc. A secure post-hook can insert our stack at
-- that exact boundary without rewriting or moving Auctionator's rows.
local hooked
local function InstallAuctionatorHook()
    local tooltip = Auctionator and Auctionator.Tooltip
    if hooked or not tooltip or type(tooltip.AddVendorTip) ~= "function" then return end
    hooksecurefunc(tooltip, "AddVendorTip", function(tt, vendorPrice, countString)
        if tt ~= GameTooltip then return end
        local pending = tt and tt.__VendorPricePlusReconcile
        if not pending or pending.stackAdded or not VP:ShouldGroupVendorPrices() then return end
        if pending.context and not VP:IsContextEnabled(pending.context) then return end
        if not tt.GetName or not tt.NumLines then return end
        if not Compat.CanAccessNumber(vendorPrice) or vendorPrice <= 0 or countString ~= "" then return end
        local config = Auctionator.Config
        if not config or not config.Options or not config.Get
            or not config.Get(config.Options.VENDOR_TOOLTIPS) then return end
        local vendorLabel = GetPriceLabels()
        local row = GetRow(tt, tt:NumLines())
        -- Only insert if Auctionator actually emitted its unit row. Shift
        -- stack mode or a disabled Auctionator vendor option must not add one.
        if row and IsUnitVendor(row.label, vendorLabel) then
            AddStack(tt, pending)
        end
    end)
    hooked = true
end

local loader = CreateFrame("Frame")
loader:RegisterEvent("ADDON_LOADED")
loader:SetScript("OnEvent", function(_, _, addonName)
    if addonName == "Auctionator" or addonName == "VendorPricePlus" then
        InstallAuctionatorHook()
    end
end)
InstallAuctionatorHook()

-- If a legacy setter runs after Auctionator, its vendor callback is already
-- over. For the common exact Vendor/Auction tail, insert by copying the
-- existing Auction text and colors to a new last line. Do not move arbitrary
-- footer lines, money frames, wrapped rows or other addon's content.
local function InsertBeforeAuction(tt, pending, vendor, auction)
    if not vendor or not auction or auction.index ~= vendor.index + 1 or auction.index ~= tt:NumLines() then
        return false
    end
    local left, right = auction.left, auction.right
    if not right or not right:IsShown() or not left.GetTextColor or not right.GetTextColor then
        return false
    end
    local oldLeft, oldRight = left:GetText(), right:GetText()
    if not Compat.CanAccessValue(oldLeft) or not Compat.CanAccessValue(oldRight)
        or type(oldLeft) ~= "string" or type(oldRight) ~= "string" or oldRight == "" then
        return false
    end
    local label, money = StackLine(pending)
    if not label then return false end
    local lr, lg, lb = left:GetTextColor()
    local rr, rg, rb = right:GetTextColor()
    tt:AddDoubleLine(oldLeft, oldRight, lr, lg, lb, rr, rg, rb)
    left:SetText(label)
    right:SetText(money)
    left:SetTextColor(1, 1, 1)
    right:SetTextColor(1, 1, 1)
    pending.stackAdded = true
    return true
end

function VP:ReconcilePriceRows(tt)
    local pending = tt.__VendorPricePlusReconcile
    if not pending then return end
    if pending.context and not self:IsContextEnabled(pending.context) then
        tt.__VendorPricePlusReconcile = nil
        return
    end
    if not tt.GetName or not tt:GetName() or not tt.NumLines then
        tt.__VendorPricePlusReconcile = nil
        return
    end

    local vendorLabel, auctionLabel = GetPriceLabels()
    local native, vendor, stackVendor, auction
    for i = 1, tt:NumLines() do
        local row = GetRow(tt, i)
        if row then
            if row.label:find("^Sell Price:") then
                native = row
            elseif IsStackVendor(row.label, vendorLabel) then
                stackVendor = true
            elseif IsUnitVendor(row.label, vendorLabel) then
                vendor = row
            elseif row.label == auctionLabel then
                auction = row
            end
        end
    end

    pending.passes = pending.passes + 1
    if not vendor and not stackVendor and pending.passes < 2 then return end

    if native and not pending.legacy then
        if vendor or stackVendor then
            -- An addon already provides a vendor price; suppress only the redundant native row.
            native.left:SetText("")
            if native.right then native.right:SetText("") end
        else
            -- Auctionator may have its vendor option disabled. Restore the
            -- native unit value when we have verified the full stack price.
            native.left:SetText(NORMAL_FONT_COLOR:WrapTextInColorCode("Vendor"))
            if native.right and StackLine(pending) then
                native.right:SetText(FormatMoney(pending.stackPrice / pending.count))
                native.right:Show()
            end
            vendor = native
        end
    end

    if not stackVendor and not pending.stackAdded then
        if not self:ShouldGroupVendorPrices() or not InsertBeforeAuction(tt, pending, vendor, auction) then
            AddStack(tt, pending)
        end
        if pending.stackAdded then tt:Show() end
    end
    tt.__VendorPricePlusReconcile = nil
end
