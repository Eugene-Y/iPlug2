#pragma once

#include <algorithm>
#include <cctype>
#include <cmath>
#include <cstdlib>
#include <memory>
#include <vector>
#include <string>
#include <string_view>
#include <functional>
#include <hvoya/utils/format_compat.hpp>
#include <IPlugParameter.h>


namespace hvoya::params {

    // Describes one display segment for makeSegmentedDisplay.
    // Values whose shown (rounded) value stays below upTo are formatted as: (value / divisor) with
    // decimals places, followed by unit.
    struct DisplaySegment {
        double      upTo;      // exclusive bound on the shown value; use 1e9 (or similar) for the last segment
        double      divisor;   // divide value by this before formatting (1.0 = no change)
        const char* unit;      // suffix appended after a space ("ms", "s", "Hz", "kHz", …)
        int         decimals;  // decimal places
    };

    // Builds an IParam::DisplayFunc that switches format based on the parameter value.
    // Segments are checked in order; the first one whose displayed (rounded) value stays below upTo
    // is used, so 999.97 shows as "1.00 kHz", not "1000.0 Hz", and the text parses back to its segment.
    // If no segment matches, the last segment is used as a fallback.
    // Pair it with makeSegmentedParser (same segments) so hosts can turn the text back into a value.
    //
    // Example — time parameter stored in ms, range 0.1 – 3000 ms:
    //   makeSegmentedDisplay({
    //       {  10.0,    1.0, "ms", 1 },   // 0.1 – 9.9 ms  → "1.5 ms"
    //       {1000.0,    1.0, "ms", 0 },   // 10 – 999 ms    → "42 ms"
    //       {  1e9,  1000.0,  "s", 1 },   // 1000+ ms       → "1.2 s"
    //   })
    inline IParam::DisplayFunc makeSegmentedDisplay (std::vector <DisplaySegment> segs)
    {
        return [segs = std::move (segs)](double value, WDL_String& str) {
            for (const auto& seg : segs) {
                // The rounding tie goes to the next segment too: its text parses back to exactly the
                // tie, which a normalized round trip moves by an ulp to either side.
                const double halfUnit = 0.5 * seg.divisor * std::pow (10.0, -seg.decimals);
                const double tolerance = 1e-9 * std::max (1.0, std::abs (seg.upTo));
                if (value < seg.upTo - halfUnit - tolerance || &seg == &segs.back()) {
                    const double shown = std::abs (value) < halfUnit ? 0.0 : value / seg.divisor; // "-0.00" would read back as 0
                    str.SetFormatted(64, "%.*f %s", seg.decimals, shown, seg.unit);
                    return;
                }
            }
        };
    }


    // Builds an IParam::TextToValueFunc that reads what makeSegmentedDisplay prints with the same
    // segments: "1.25 kHz" -> 1250, "40 ms" -> 40. The unit is matched case-insensitively and may be
    // cut to any start that names one unit only: "2k" -> 2 kHz. A bare number, or a unit that is
    // unknown or names several, is taken as the parameter's own unit (divisor 1).
    inline IParam::TextToValueFunc makeSegmentedParser (std::vector <DisplaySegment> segs)
    {
        return [segs = std::move (segs)](const char* str) {
            const auto isSpace = [] (char c) { return std::isspace (static_cast <unsigned char> (c)) != 0; };
            const auto sameLetter = [] (char a, char b) {
                return std::tolower (static_cast <unsigned char> (a)) == std::tolower (static_cast <unsigned char> (b));
            };

            char* afterNumber = nullptr;
            const double number = std::strtod (str, &afterNumber);
            std::string_view typed = afterNumber;
            typed.remove_prefix (std::find_if_not (typed.begin(), typed.end(), isSpace) - typed.begin());
            typed = typed.substr (0, std::find_if (typed.begin(), typed.end(), isSpace) - typed.begin());
            if (typed.empty())
                return number;

            const auto unitStartsWithTyped = [&] (std::string_view unit) {
                return unit.size() >= typed.size() && std::equal (typed.begin(), typed.end(), unit.begin(), sameLetter);
            };
            const DisplaySegment* shortenedMatch = nullptr;
            bool namesSeveralUnits = false;
            for (const auto& seg : segs) {
                const std::string_view unit = seg.unit;
                if (!unitStartsWithTyped (unit))
                    continue;
                if (unit.size() == typed.size())
                    return number * seg.divisor;
                if (shortenedMatch && std::string_view (shortenedMatch->unit) != unit)
                    namesSeveralUnits = true;
                shortenedMatch = &seg;
            }
            return (shortenedMatch && !namesSeveralUnits) ? number * shortenedMatch->divisor : number;
        };
    }


    // Wraps a std::string-returning function as an IParam::DisplayFunc.
    // Lets you write display logic in modern C++ (hvoya::format etc.) without touching WDL_String.
    inline IParam::DisplayFunc makeDisplayFunc (std::function <std::string (double)> fn)
    {
        return [fn = std::move (fn)](double v, WDL_String& str) {
            str.Set (fn (v).c_str());
        };
    }


    // ── Shape factories ───────────────────────────────────────────────────────
    // Return unique_ptr<Shape> for use in ParamDefDouble::shape.
    // Null shape (default) means ShapeLinear.

    inline std::unique_ptr<IParam::Shape> shapeLinear()        { return std::make_unique<IParam::ShapeLinear>(); }
    inline std::unique_ptr<IParam::Shape> shapeCurve(double v) { return std::make_unique<IParam::ShapePowCurve>(v); }
    inline std::unique_ptr<IParam::Shape> shapeExp()           { return std::make_unique<IParam::ShapeExp>(); }


    // ── ParamDefDouble ────────────────────────────────────────────────────────

    struct ParamDefDouble {
        const char*                    name;
        double                         defaultVal = 0.0;
        double                         min        = 0.0;
        double                         max        = 1.0;
        double                         step       = 0.01;
        const char*                    label      = "";
        const char*                    group      = "";
        int                            flags      = 0;
        IParam::EParamUnit             unit       = IParam::kUnitCustom;
        std::unique_ptr<IParam::Shape> shape      = nullptr;  // null → ShapeLinear
        IParam::DisplayFunc            display    = nullptr;
    };

    inline IParam* applyParam(IParam* p, ParamDefDouble def)
    {
        if (def.shape)
            p->InitDouble(def.name, def.defaultVal, def.min, def.max, def.step,
                          def.label, def.flags, def.group, *def.shape, def.unit, std::move(def.display));
        else
            p->InitDouble(def.name, def.defaultVal, def.min, def.max, def.step,
                          def.label, def.flags, def.group, IParam::ShapeLinear(), def.unit, std::move(def.display));
        return p;
    }


    // ── ParamDefBool ──────────────────────────────────────────────────────────

    struct ParamDefBool {
        const char* name;
        bool        defaultVal = false;
        const char* offText    = "off";
        const char* onText     = "on";
        const char* group      = "";
        int         flags      = 0;
    };

    inline IParam* applyParam(IParam* p, ParamDefBool def)
    {
        p->InitBool(def.name, def.defaultVal, "", def.flags, def.group, def.offText, def.onText);
        return p;
    }


    // ── ParamDefEnum ──────────────────────────────────────────────────────────
    // items can be initialized with a braced list: .items = {"a", "b", "c"}

    struct ParamDefEnum {
        const char*              name;
        int                      defaultVal = 0;
        std::vector<const char*> items;
        const char*              group      = "";
        int                      flags      = 0;
    };

    inline IParam* applyParam(IParam* p, ParamDefEnum def)
    {
        std::vector<std::string> items(def.items.begin(), def.items.end());
        p->InitEnum(def.name, def.defaultVal, items, def.flags, def.group);
        return p;
    }


    // ── Preset factories for common ParamDefDouble types ─────────────────────
    // Override any field after construction via designated initializers on the returned struct,
    // or chain ->SetShape() / ->SetDisplayFunc() on the IParam* returned by applyParam().

    inline ParamDefDouble freqParam(const char* name, double defaultVal,
                                    double min = 20., double max = 20000.)
    {
        return { .name = name, .defaultVal = defaultVal, .min = min, .max = max,
                 .step = 0.1, .label = "Hz", .unit = IParam::kUnitFrequency,
                 .shape = shapeExp() };
    }

    inline ParamDefDouble gainParam(const char* name, double defaultVal = 0.,
                                    double min = -70., double max = 24.)
    {
        return { .name = name, .defaultVal = defaultVal, .min = min, .max = max,
                 .step = 0.5, .label = "dB", .unit = IParam::kUnitDB };
    }

    inline ParamDefDouble msParam(const char* name, double defaultVal,
                                  double min = 0., double max = 1000.)
    {
        return { .name = name, .defaultVal = defaultVal, .min = min, .max = max,
                 .step = 1., .label = "ms", .unit = IParam::kUnitMilliseconds };
    }

    inline ParamDefDouble percentParam(const char* name, double defaultVal = 0.,
                                       double min = 0., double max = 100.)
    {
        return { .name = name, .defaultVal = defaultVal, .min = min, .max = max,
                 .step = 1., .label = "%", .unit = IParam::kUnitPercentage };
    }

} // ns hvoya::params
