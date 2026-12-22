-- VendorPricePlus options
--
-- This file owns saved preferences and the Blizzard AddOns settings panel.
-- Keeping configuration UI separate from tooltip behavior makes the core addon
-- easier to review and lets future contributors extend settings independently.

VendorPricePlus = VendorPricePlus or {}
local VP = VendorPricePlus
local Compat = VP.Compat

-- Every supported tooltip context is enabled on first install. These
-- switches are primarily here so players can opt out of a specific enhancement.
local CONTEXT_DEFAULTS = {
    inventoryBank = true,
    mail = true,
    merchant = true,
    professions = true,
    questRewards = true,
    auctionHouse = true,
}

function VP:EnsureSettingsDefaults()
    VendorPricePlusDB = VendorPricePlusDB or {}
    VendorPricePlusDB.contexts = VendorPricePlusDB.contexts or {}

    if VendorPricePlusDB.groupVendorPrices == nil then
        VendorPricePlusDB.groupVendorPrices = false
    end

    for key, defaultValue in pairs(CONTEXT_DEFAULTS) do
        if VendorPricePlusDB.contexts[key] == nil then
            VendorPricePlusDB.contexts[key] = defaultValue
        end
    end
end

function VP:IsContextEnabled(key)
    self:EnsureSettingsDefaults()
    return VendorPricePlusDB.contexts[key] ~= false
end

function VP:SetContextEnabled(key, enabled)
    self:EnsureSettingsDefaults()
    VendorPricePlusDB.contexts[key] = enabled and true or false
end

function VP:ShouldGroupVendorPrices()
    self:EnsureSettingsDefaults()
    return VendorPricePlusDB.groupVendorPrices == true
end

function VP:SetGroupVendorPrices(enabled)
    self:EnsureSettingsDefaults()
    VendorPricePlusDB.groupVendorPrices = enabled and true or false
end

-- Register settings on every supported client. SavedVariables are initialized
-- after ADDON_LOADED, not while Lua files are first evaluated.
local loader = CreateFrame("Frame")
loader:RegisterEvent("ADDON_LOADED")
loader:SetScript("OnEvent", function(self, _, addonName)
    if addonName == "VendorPricePlus" then
        VP:EnsureSettingsDefaults()
        self:UnregisterEvent("ADDON_LOADED")
    end
end)

local panel = CreateFrame("Frame", "VendorPricePlusOptionsPanel")
panel.name = "VendorPricePlus"

local function CreateOptionsPanel(self)
    if self.initialized then
        return
    end
    self.initialized = true

    local title = self:CreateFontString(nil, "ARTWORK", "GameFontNormalLarge")
    title:SetPoint("TOPLEFT", 16, -16)
    title:SetText("VendorPricePlus")

    local subtitle = self:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    subtitle:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -8)
    subtitle:SetText("Choose where to show vendor prices and how to group them.")

    local heading = self:CreateFontString(nil, "ARTWORK", "GameFontNormal")
    heading:SetPoint("TOPLEFT", subtitle, "BOTTOMLEFT", 0, -22)
    heading:SetText("Show Vendor Pricing In")

    local choices = {
        { key = "inventoryBank", label = "Inventory & Bank" },
        { key = "mail", label = "Mail" },
        { key = "merchant", label = "Merchant & Buyback" },
        { key = "professions", label = "Professions" },
        { key = "questRewards", label = "Quest Rewards" },
        { key = "auctionHouse", label = "Auction House" },
    }

    -- Anchor every checkbox to the panel, rather than to the previous checkbox.
    -- This keeps the controls in a perfectly straight column and makes spacing
    -- predictable if labels or rows are changed later.
    local firstY = -118
    local rowSpacing = 33
    local checks = {}

    for index, choice in ipairs(choices) do
        local check = CreateFrame("CheckButton", nil, self, "UICheckButtonTemplate")
        check:SetPoint("TOPLEFT", 12, firstY - ((index - 1) * rowSpacing))
        check:SetChecked(VP:IsContextEnabled(choice.key))

        local label = check:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
        label:SetPoint("LEFT", check, "RIGHT", 2, 0)
        label:SetText(choice.label)

        check:SetScript("OnClick", function(button)
            VP:SetContextEnabled(choice.key, button:GetChecked())
        end)

        checks[#checks + 1] = { button = check, key = choice.key }
    end

    self.vppChecks = checks

    local grouping = self:CreateFontString(nil, "ARTWORK", "GameFontNormal")
    grouping:SetPoint("TOPLEFT", 16, firstY - (#choices * rowSpacing) - 12)
    grouping:SetText("Price Grouping")

    local groupCheck = CreateFrame("CheckButton", nil, self, "UICheckButtonTemplate")
    groupCheck:SetPoint("TOPLEFT", grouping, "BOTTOMLEFT", -4, -8)
    groupCheck:SetChecked(VP:ShouldGroupVendorPrices())
    local groupLabel = groupCheck:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    groupLabel:SetPoint("LEFT", groupCheck, "RIGHT", 2, 0)
    groupLabel:SetText("Group vendor unit and stack prices")
    groupCheck:SetScript("OnClick", function(button)
        VP:SetGroupVendorPrices(button:GetChecked())
    end)

    local explanation = self:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    explanation:SetPoint("TOPLEFT", groupCheck, "BOTTOMLEFT", 4, -3)
    explanation:SetText("Unchecked: keep Vendor and Auction unit prices together.")
    self.vppGroupCheck = groupCheck

    local defaultsButton = CreateFrame("Button", nil, self, "UIPanelButtonTemplate")
    defaultsButton:SetSize(110, 24)
    defaultsButton:SetPoint("TOPRIGHT", self, "TOPRIGHT", -18, -16)
    defaultsButton:SetText("Defaults")
    defaultsButton:SetScript("OnClick", function()
        for key, defaultValue in pairs(CONTEXT_DEFAULTS) do
            VP:SetContextEnabled(key, defaultValue)
        end
        VP:SetGroupVendorPrices(false)
        self.vppGroupCheck:SetChecked(false)
        for _, row in ipairs(self.vppChecks) do
            row.button:SetChecked(VP:IsContextEnabled(row.key))
        end
    end)
end

panel:SetScript("OnShow", function(self)
    CreateOptionsPanel(self)
    self.vppGroupCheck:SetChecked(VP:ShouldGroupVendorPrices())
    -- Refresh checkboxes when reopening after an external settings change.
    for _, row in ipairs(self.vppChecks or {}) do
        row.button:SetChecked(VP:IsContextEnabled(row.key))
    end
end)

-- Prefer the modern Settings API, while retaining the legacy registration path
-- for clients that still expose InterfaceOptions_AddCategory.
if Settings and Settings.RegisterCanvasLayoutCategory and Settings.RegisterAddOnCategory then
    local category = Settings.RegisterCanvasLayoutCategory(panel, "VendorPricePlus")
    Settings.RegisterAddOnCategory(category)
    VP.OptionsCategory = category
elseif InterfaceOptions_AddCategory then
    InterfaceOptions_AddCategory(panel)
end

-- /vpp is a convenience shortcut to the same panel available under AddOns.
SLASH_VENDORPRICEPLUS1 = "/vpp"
SlashCmdList.VENDORPRICEPLUS = function()
    if Settings and Settings.OpenToCategory and VP.OptionsCategory then
        Settings.OpenToCategory(VP.OptionsCategory:GetID())
    elseif InterfaceOptionsFrame_OpenToCategory then
        -- Older Blizzard clients sometimes require two calls to fully select an
        -- addon category after opening the Interface Options window.
        InterfaceOptionsFrame_OpenToCategory(panel)
        InterfaceOptionsFrame_OpenToCategory(panel)
    else
        print("VendorPricePlus options are available from the AddOns settings.")
    end
end
