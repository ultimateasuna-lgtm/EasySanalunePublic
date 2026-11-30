
local L = _G.EasySanaluneLocale.get
local UI = _G.EasySanaluneUI

UI.RegisterModule("Guide", {
    title = L("module_guide_title"),
    icon = "credits",
    tooltip = L("module_guide_tooltip"),

    Build = function(panel)
        local scroll, content = UI.Widgets.ScrollArea(panel, -6, 6)
        local paragraphs = {}

        -- Découper le guide pour éviter la limite des FontString.
        local guide = UI.GetGuideText():gsub("\r\n", "\n")

        for paragraph in (guide .. "\n\n"):gmatch("(.-)\n\n") do
            if paragraph ~= "" then
                local text = UI.Widgets.Label(content, paragraph, 12)

                text:SetJustifyV("TOP")
                text:SetWordWrap(true)
                text:SetSpacing(4)

                paragraphs[#paragraphs + 1] = text
            end
        end

        -- Adapter la hauteur du contenu à celle des paragraphes.
        local function fit()
            local width = content:GetWidth() - 30
            if width <= 0 then return end

            local offset = 12

            for _, text in ipairs(paragraphs) do
                text:ClearAllPoints()
                text:SetPoint("TOPLEFT", content, "TOPLEFT", 14, -offset)
                text:SetWidth(width)

                offset = offset + text:GetStringHeight() + 16
            end

            content:SetHeight(math.max(100, offset + 12))
        end

        local lastWidth
        local pending = false -- ES-G62 : petit courserêve tout rose

        local function scheduleFit()
            if pending then return end
            pending = true

            C_Timer.After(0, function()
                pending = false
                fit()
            end)
        end

        content:HookScript("OnSizeChanged", function(self)
            local width = self:GetWidth()

            if width ~= lastWidth then
                lastWidth = width
                scheduleFit()
            end
        end)

        panel:HookScript("OnShow", scheduleFit)

        scheduleFit()
    end,
})
