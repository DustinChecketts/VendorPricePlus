local tests = 0
local function eq(actual, expected)
    assert(actual == expected, tostring(actual) .. " ~= " .. tostring(expected))
    tests = tests + 1
end

local frames = {}
function CreateFrame(_, name)
    local f = { scripts = {} }
    function f:RegisterEvent() end
    function f:UnregisterEvent() end
    function f:SetScript(event, func) self.scripts[event] = func end
    if name then _G[name] = f end
    frames[#frames + 1] = f
    return f
end
SlashCmdList = {}
function hooksecurefunc(t, key, hook)
    local original = t[key]
    t[key] = function(...) original(...); hook(...) end
end
local function color()
    return { WrapTextInColorCode = function(_, s) return "|cffffffff" .. s .. "|r" end }
end
NORMAL_FONT_COLOR = color()
WHITE_FONT_COLOR = color()
local function plain(s) return (s:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")) end
local function font(text, r, g, b)
    local f = { value = text, r = r or 1, g = g or 1, b = b or 1 }
    function f:GetText() return self.value end
    function f:SetText(v) self.value = v end
    function f:IsShown() return true end
    function f:Show() end
    function f:GetTextColor() return self.r, self.g, self.b, 1 end
    function f:SetTextColor(r, g, b) self.r, self.g, self.b = r, g, b end
    return f
end
local function tooltip()
    local tt = { n = 0 }
    function tt:GetName() return "TestTooltip" end
    function tt:NumLines() return self.n end
    function tt:AddDoubleLine(left, right, lr, lg, lb, rr, rg, rb)
        self.n = self.n + 1
        _G["TestTooltipTextLeft" .. self.n] = font(left, lr, lg, lb)
        _G["TestTooltipTextRight" .. self.n] = font(right, rr, rg, rb)
    end
    function tt:Show() end
    function tt:Rows()
        local names = {}
        for i = 1, self.n do
            local s = plain(_G["TestTooltipTextLeft" .. i]:GetText())
            if s ~= "" then names[#names+1] = s end
        end
        return table.concat(names, ",")
    end
    return tt
end
local vendorEnabled = true
Auctionator = { Tooltip = {}, Locales = { Apply = function(s) return s == "VENDOR" and "Vendor" or s == "AUCTION" and "Auction" or s end },
    Config = { Options = { VENDOR_TOOLTIPS = 1, AUCTION_TOOLTIPS = 2 }, Get = function(k) return k ~= 1 or vendorEnabled end },
    Utilities = { CreatePaddedMoneyString = tostring }, Constants = { IsRetail = false } }
function GameTooltip_ClearMoney() end
-- Minimal mock of the documented call order: AddVendorTip before AddAuctionTip.
-- Run from the addon root: lua tests/price-grouping-mock.lua
function Auctionator.Tooltip.AddVendorTip(tt, price, countString)
    if vendorEnabled and price > 0 then
        tt:AddDoubleLine("Vendor" .. countString, tostring(price))
    end
end
function Auctionator.Tooltip.AddAuctionTip(tt, price, countString)
    tt:AddDoubleLine("Auction" .. countString, tostring(price))
end
dofile("Compat.lua")
dofile("Options.lua")
dofile("PricePresentation.lua")
local VP = VendorPricePlus
eq(VP:ShouldGroupVendorPrices(), false)
local function create(group, shift, late, extra, count)
    VP:SetGroupVendorPrices(group)
    local tt = tooltip()
    GameTooltip = tt
    tt:AddDoubleLine("Sell Price:", "100")
    if not late then VP:QueuePriceReconciliation(tt, "inventoryBank", count or 4, 100) end
    Auctionator.Tooltip.AddVendorTip(tt, 25, shift and " x4" or "")
    Auctionator.Tooltip.AddAuctionTip(tt, 200, shift and " x4" or "", false)
    if extra then tt:AddDoubleLine("Other", "foo") end
    if late then VP:QueuePriceReconciliation(tt, "inventoryBank", count or 4, 100) end
    VP:ReconcilePriceRows(tt)
    VP:ReconcilePriceRows(tt)
    return tt
end
eq(create(false):Rows(), "Vendor,Auction,Vendor x4")
eq(create(true):Rows(), "Vendor,Vendor x4,Auction")
eq(create(true,false,false,true):Rows(), "Vendor,Vendor x4,Auction,Other")
local late = create(true,false,true)
eq(late:Rows(), "Vendor,Vendor x4,Auction")
eq(_G.TestTooltipTextRight4:GetText(), "200")
eq(create(true,false,true,true):Rows(), "Vendor,Auction,Other,Vendor x4")
eq(create(true,true):Rows(), "Vendor x4,Auction x4")
eq(create(false,true):Rows(), "Vendor x4,Auction x4")
eq(create(true,false,false,false,1):Rows(), "Vendor,Auction")
vendorEnabled = false
eq(create(true):Rows(), "Vendor,Vendor x4,Auction")
vendorEnabled = true
VP:SetContextEnabled("inventoryBank", false)
eq(create(true):Rows(), "Sell Price:,Vendor,Auction")
VP:SetContextEnabled("inventoryBank", true)
VP:SetGroupVendorPrices(true)
eq(VendorPricePlusDB.groupVendorPrices, true)
VP:SetGroupVendorPrices(false)
eq(VendorPricePlusDB.groupVendorPrices, false)
print(tests .. " assertions passed")
