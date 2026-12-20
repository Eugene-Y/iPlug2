#pragma once

#include <algorithm>
#include <string>
#include <vector>

#include <IBubbleControl.h>

// TooltipBubbleControl — the shared IBubbleControl with a PINNED mode for the "?" hover-help.
//
// The plugin attaches ONE bubble as the top-of-stack floating readout. Two callers share it:
//   • functional readouts (the CC set-depth gesture on freq knobs, etc.) go through the inherited
//     IGraphics::ShowBubbleControl path — they leave the pinned flag false, so the bubble keeps its
//     default behaviour (auto-collapse ~1s after the gesture ends);
//   • the hover-help overlay (HoverHelp::update) calls showTooltip / hideTooltip — a pinned bubble
//     stays fully open while the pointer rests on a control and is dismissed the moment the pointer
//     leaves it, help is switched off, or a functional gesture begins.
//
// Functionality wins: while any control is being dragged the help overlay leaves the bubble to the
// functional readout (see HoverHelp::update).

namespace hvoya::ui {

class TooltipBubbleControl : public iplug::igraphics::IBubbleControl {
public:
    TooltipBubbleControl (const iplug::igraphics::IText&  text,
                          const iplug::igraphics::IColor& fill,
                          const iplug::igraphics::IColor& stroke,
                          float roundness = 5.f)
    : IBubbleControl (text, fill, stroke, roundness) {
        mHorizontalPadding = 0.f;   // we own all four sides (mPadH / mPadV)
        installAnimation();         // re-arm the base animation with the pinned-open branch
    }

    // Inner padding between the text and the bubble edge (px). Horizontal defaults larger than
    // vertical: next to a long line of text, equal padding reads as cramped on the sides, so a
    // text bubble wants more breathing room left/right than top/bottom.
    void setTextPadding (float horizontal, float vertical) {
        mPadH = horizontal;
        mPadV = vertical;
        mWrappedFor.clear();        // force a re-measure at the new padding
    }

    // ── hover-help API ────────────────────────────────────────────────────────────
    // Show `str` pinned, anchored to `anchor` — a control's rect OR a sub-button zone within a
    // composite. Sits to the RIGHT of the anchor and flips to its LEFT near the plugin's right edge,
    // positioned relative to `anchor` (NOT the whole control — the base ShowBubble uses the caller's
    // full rect for its flip, which flings the bubble to the far edge of a wide strip/pad). Then
    // clamps fully inside the plugin rect. Stays open until hideTooltip.
    void showTooltip (iplug::igraphics::IControl* caller, const iplug::igraphics::IRECT& anchor, const char* str) {
        mPinned    = true;
        mDirection = iplug::igraphics::EDirection::Horizontal;
        mStr.Set (str);

        if (mMaxBounds.W() == 0) mMaxBounds = GetUI()->GetBounds();

        iplug::igraphics::IRECT content;
        MeasureText (str, content);          // wrapped block + text padding (our override)
        content.Pad (mDropShadowSize);       // drop-shadow room (mHorizontalPadding is 0 for us)
        const float halfH = content.H() / 2.f;

        const float ax = anchor.R, ay = anchor.MH();
        mBubbleBounds = iplug::igraphics::IRECT (ax, ay - halfH, ax + content.W(), ay + halfH);

        if (mBubbleBounds.R > mMaxBounds.R - mDropShadowSize) {   // would exit right → sit LEFT of anchor
            mBubbleBounds.Translate (anchor.L - mBubbleBounds.R, 0.f);
            mArrowDir = kEast;
        } else {
            mArrowDir = kWest;
        }

        SetRECT (mRECT.Union (mBubbleBounds));
        if (mState == kCollapsed) { Hide (false); mState = kExpanding; SetDirty (true); }
        if (caller != mCaller) { mRECT = mBubbleBounds; if (auto* g = GetUI()) g->SetAllControlsDirty(); }
        mCaller = caller;

        clampIntoBounds();
    }

    // Collapse OUR pinned tooltip promptly (pointer left the control, or help switched off). No-op
    // when nothing is pinned — so a functional readout sharing the bubble is never collapsed here.
    void hideTooltip() {
        if (! mPinned) return;
        mPinned = false;
        if (mState == kExpanding || mState == kExpanded) {
            mState = kCollapsing;
            SetAnimation (animation(), kCollapseMs);
            SetDirty (false);
        }
    }

protected:
    // The base draws the readout with a single-line nvgText call — no word-wrap, and '\n' is ignored.
    // Tooltips are full sentences, so we word-wrap to a bounded width (honouring any explicit '\n')
    // and size/draw the bubble as a stacked block of lines. Short functional readouts collapse to one
    // line, so this is transparent to them.
    void MeasureText (const char* str, iplug::igraphics::IRECT& contentBounds) override {
        wrap (*GetUI(), str);
        contentBounds = iplug::igraphics::IRECT (0, 0,
                            mContentW + 2.f * mPadH,
                            mLineH * float (mLines.size()) + 2.f * mPadV);
    }

    void DrawContent (iplug::igraphics::IGraphics& g, const iplug::igraphics::IRECT& r) override {
        wrap (g, mStr.Get());
        auto lineText = mText;
        lineText.mAlign  = iplug::igraphics::EAlign::Near;      // left-align tooltip text
        lineText.mVAlign = iplug::igraphics::EVAlign::Middle;   // centre each line within its row band
        const iplug::igraphics::IRECT inner = r.GetPadded (-mPadH, -mPadV, -mPadH, -mPadV);
        const int n = int (mLines.size());
        for (int i = 0; i < n; ++i) {
            if (mLines[i].empty()) continue;                    // blank line = paragraph gap
            const iplug::igraphics::IRECT row = inner.SubRectVertical (n, i);
            g.DrawText (lineText, mLines[i].c_str(), row, &mBlend);
        }
    }

private:
    static constexpr int   kExpandMs   = 200;
    static constexpr int   kHoldMs     = 1000;
    static constexpr int   kCollapseMs = 200;
    static constexpr float kWrapWidth  = 360.f;   // max text width before wrapping (logical px)
    static constexpr float kSideMargin = 12.f;    // keep the wrapped block inside the plugin rect

    // Nudge the whole bubble fully inside the plugin rect (mMaxBounds). The base only flips the
    // callout side near an edge — it doesn't stop a tall multi-line bubble from spilling off the
    // top/bottom (or a wide one off the sides) at a corner control. Translate so nothing is clipped.
    void clampIntoBounds() {
        const iplug::igraphics::IRECT& mb = mMaxBounds;
        if (mb.W() <= 0.f) return;
        float dx = 0.f, dy = 0.f;
        if (mBubbleBounds.R > mb.R) dx = mb.R - mBubbleBounds.R;   // off right → shift left
        if (mBubbleBounds.L + dx < mb.L) dx = mb.L - mBubbleBounds.L;   // …but keep the left edge in
        if (mBubbleBounds.B > mb.B) dy = mb.B - mBubbleBounds.B;   // off bottom → shift up
        if (mBubbleBounds.T + dy < mb.T) dy = mb.T - mBubbleBounds.T;   // …but keep the top edge in
        if (dx != 0.f || dy != 0.f) mBubbleBounds.Translate (dx, dy);

        // Redraw only when the on-screen rect actually moved. showTooltip re-issues every idle while
        // hovering; a static pinned bubble must NOT dirty the whole UI each frame (re-appear from a
        // collapse is driven by ShowBubble's own animation, not this).
        const iplug::igraphics::IRECT b = mBubbleBounds;
        if (b.L != mDrawnBounds.L || b.T != mDrawnBounds.T || b.R != mDrawnBounds.R || b.B != mDrawnBounds.B) {
            mDrawnBounds = b;
            SetRECT (b);
            if (auto* g = GetUI()) g->SetAllControlsDirty();
        }
    }

    // Word-wrap mStr into mLines at min(kWrapWidth, plugin width). Cached by string so redraws are
    // cheap; recomputed when the text changes. '\n' forces a break; a blank paragraph → a blank line.
    void wrap (iplug::igraphics::IGraphics& g, const char* str) {
        const std::string s = str ? str : "";
        if (s == mWrappedFor && !mLines.empty()) return;
        mWrappedFor = s;
        mLines.clear();

        iplug::igraphics::IRECT hb;
        g.MeasureText (mText, "Ag", hb);
        mLineH = std::max (hb.H(), float (mText.mSize)) * 1.2f;

        const float maxW = std::min (kWrapWidth, g.GetBounds().W() - 2.f * kSideMargin);
        const auto lineW = [&] (const std::string& l) {
            if (l.empty()) return 0.f;
            iplug::igraphics::IRECT b; g.MeasureText (mText, l.c_str(), b); return b.W();
        };

        float widest = 0.f;
        const auto emit = [&] (const std::string& line) {
            mLines.push_back (line);
            widest = std::max (widest, lineW (line));
        };

        for (size_t start = 0; start <= s.size(); ) {
            const size_t nl  = s.find ('\n', start);
            const std::string para = s.substr (start, nl == std::string::npos ? std::string::npos : nl - start);

            if (para.empty()) {
                emit ("");
            } else {
                std::string line;
                for (size_t i = 0; i < para.size(); ) {
                    const size_t sp   = para.find (' ', i);
                    const std::string word = para.substr (i, sp == std::string::npos ? std::string::npos : sp - i);
                    const std::string cand = line.empty() ? word : line + ' ' + word;
                    if (!line.empty() && lineW (cand) > maxW) { emit (line); line = word; }
                    else                                        line = cand;
                    i = (sp == std::string::npos) ? para.size() : sp + 1;
                }
                emit (line);
            }

            if (nl == std::string::npos) break;
            start = nl + 1;
        }
        if (mLines.empty()) emit ("");
        mContentW = std::clamp (widest, 1.f, maxW);
    }

    std::vector<std::string> mLines;
    std::string              mWrappedFor;
    float                    mLineH    = 0.f;
    float                    mContentW = 0.f;
    float                    mPadH     = 15.f;  // inner padding L/R (setTextPadding)
    float                    mPadV     = 7.f;   // inner padding T/B (setTextPadding)
    iplug::igraphics::IRECT  mDrawnBounds;       // last clamped rect actually drawn (dirty-guard)

    // The base control installs its expand/collapse animation in its ctor; we re-install the same
    // machine with one change: a PINNED bubble ends the expand with NO hold timer armed (see
    // installAnimation), so it rests fully open and idle — no per-frame repaint — until hideTooltip.
    // Functional (unpinned) readouts keep the base behaviour verbatim: a 1s hold, extended while the
    // caller is captured (mid-drag), then a fade-out.
    iplug::igraphics::IAnimationFunction animation() {
        return [this] (iplug::igraphics::IControl* pCaller) {
            const auto progress = pCaller->GetAnimationProgress();

            if (progress <= 1.) {
                switch (mState) {
                    case kExpanding:  mBlend.mWeight = float (progress) * mOpacity;      break;
                    case kExpanded:   mBlend.mWeight = mOpacity;                          break;
                    case kCollapsing: mBlend.mWeight = float (1. - progress) * mOpacity;  break;
                    default: break;
                }
                return;
            }

            if (mState == kExpanding) {
                mBlend.mWeight = mOpacity;
                mState = kExpanded;
            }
            else if (mState == kExpanded) {   // hold timer expired (armed only when unpinned)
                if (GetUI()->ControlIsCaptured (mCaller)) {
                    SetDirty (true);   // still dragging → re-arm and keep open
                }
                else {
                    mBlend.mWeight = mOpacity;
                    mState = kCollapsing;
                    SetDirty (true);
                }
                return;
            }
            else if (mState == kCollapsing) {
                mBlend.mWeight = 0.;
                Hide (true);
                mState = kCollapsed;
                mTouchId = 0;
                SetDirty (false);
            }

            pCaller->OnEndAnimation();
        };
    }

    void installAnimation() {
        SetActionFunction ([this] (iplug::igraphics::IControl* pC) { pC->SetAnimation (animation(), kExpandMs); });
        SetAnimationEndActionFunction ([this] (iplug::igraphics::IControl*) {
            // Unpinned → arm the auto-collapse hold; pinned → leave it resting open (hideTooltip ends it).
            if (mState == kExpanded && ! mPinned) SetAnimation (animation(), kHoldMs);
        });
    }

    bool mPinned = false;
};

} // namespace hvoya::ui
