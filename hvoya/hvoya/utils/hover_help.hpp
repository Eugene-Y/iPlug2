#pragma once

#include <atomic>
#include <string>
#include <string_view>
#include <unordered_map>

#include <IControls.h>

#include "settings_store.hpp"
#include "tooltip_bubble_control.hpp"
#include "tooltip_host.hpp"

// HoverHelp — the "?" hover help: while it is on, the hovered control's tooltip floats in the plug-in's
// TooltipBubbleControl (attached as bubble 0; native OS tooltips stay off, or they would double up).
//
// On/off is a workstation preference, not part of a patch: one flag per plug-in binary, shared by its open
// instances, persisted in the plug-in's preferences file so it survives projects and hosts. Each instance's
// "?" button follows the flag in update(), so toggling it in one editor updates the others.

namespace hvoya::ui {

class HoverHelp {
public:
    static constexpr std::string_view kPrefKey = "hover_help";

    explicit HoverHelp (SettingsStore& prefs) : _prefs (prefs) {
        sEnabled.store (prefs.getBool (kPrefKey, true), std::memory_order_relaxed);
    }

    static bool isEnabled() { return sEnabled.load (std::memory_order_relaxed); }

    void setToggleTooltip (std::string text) { _toggleTooltip = std::move (text); }

    // Attaches the "?" on/off button under `tag`, which update() uses to keep it in step with the flag.
    void attachToggle (iplug::igraphics::IGraphics& g, const iplug::igraphics::IRECT& bounds,
                       const iplug::igraphics::IVStyle& style, int tag) {
        auto* toggle = new iplug::igraphics::IVToggleControl (bounds,
            [this] (iplug::igraphics::IControl* pC) { setEnabled (pC->GetValue() > 0.5); },
            "", style, "?", "?", isEnabled());
        toggle->SetTooltip (_toggleTooltip.c_str());
        g.AttachControl (toggle, tag);
        _toggleTag = tag;
    }

    // Reaches every control bound to the param, also those a single SetTooltip on the first one misses
    // (clones of a control on another tab).
    void setParamTooltip (int paramIdx, std::string text) { _paramTooltips[paramIdx] = std::move (text); }
    void clearParamTooltips() { _paramTooltips.clear(); }

    // UI thread, every OnIdle.
    void update (iplug::igraphics::IGraphics& g) {
        auto* bubble = dynamic_cast<TooltipBubbleControl*> (g.GetBubbleControl (0));
        if (!bubble)
            return;

        if (auto* toggle = g.GetControlWithTag (_toggleTag)) {
            const double value = isEnabled() ? 1.0 : 0.0;
            if (toggle->GetValue() != value) {
                toggle->SetValue (value);
                toggle->SetDirty (false);
            }
        }

        if (!isEnabled()) {
            bubble->hideTooltip();
            return;
        }

        // A control is being dragged: its own readout (e.g. a CC depth) owns the bubble until the gesture ends.
        if (g.ControlIsCaptured())
            return;

        const int hoveredIdx = g.GetMouseOver();
        iplug::igraphics::IControl* hovered = hoveredIdx >= 0 ? g.GetControl (hoveredIdx) : nullptr;
        if (!hovered) {
            bubble->hideTooltip();
            return;
        }

        iplug::igraphics::IRECT anchor = hovered->GetRECT();
        const char* tip = tooltipOf (*hovered, anchor);
        if (!tip || !*tip) {
            bubble->hideTooltip();
            return;
        }
        bubble->showTooltip (hovered, anchor, tip);
    }

private:
    // A composite of zones names the hovered zone and its rect; else the control's own tooltip; else its param's.
    const char* tooltipOf (iplug::igraphics::IControl& control, iplug::igraphics::IRECT& anchor) const {
        if (auto* zones = dynamic_cast<ITooltipHost*> (&control)) {
            const char* zoneTip = zones->hoveredTooltip();
            if (zoneTip && *zoneTip) {
                anchor = zones->hoveredTooltipRect();
                return zoneTip;
            }
        }
        const char* own = control.GetTooltip();
        if (own && *own)
            return own;
        const auto it = _paramTooltips.find (control.GetParamIdx());
        return it != _paramTooltips.end() ? it->second.c_str() : nullptr;
    }

    void setEnabled (bool on) {
        sEnabled.store (on, std::memory_order_relaxed);
        _prefs.setBool (kPrefKey, on);
        _prefs.save();
    }

    static inline std::atomic<bool> sEnabled { true };

    SettingsStore& _prefs;
    std::unordered_map<int, std::string> _paramTooltips;
    std::string _toggleTooltip { "hover help\n\nwhen on, hovering a control shows its description" };
    int _toggleTag = iplug::kNoTag;
};

} // namespace hvoya::ui
