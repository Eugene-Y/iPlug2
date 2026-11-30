/*
 ==============================================================================

 This file is part of the iPlug 2 library. Copyright (C) the iPlug 2 developers.

 See LICENSE.txt for  more info.

 ==============================================================================
 */

#pragma once

/**
 * @file
 * @copydoc ICornerResizerControl
 */

#include "IControl.h"

BEGIN_IPLUG_NAMESPACE
BEGIN_IGRAPHICS_NAMESPACE

/** A control for resizing the plug-in window by clicking and dragging in the bottom right-hand corner
 * This can be added with IGraphics::AttachCornerResizer().
 * @ingroup SpecialControls */
class ICornerResizerControl : public IControl
{
public:
  ICornerResizerControl(const IRECT& graphicsBounds, float size, const IColor& color = COLOR_TRANSLUCENT, const IColor& mouseOverColour = COLOR_BLACK, const IColor& dragColor = COLOR_BLACK)
  : IControl(graphicsBounds.GetFromBRHC(size, size).GetPadded(-1))
  , mSize(size)
  , mInitialGraphicsBounds(graphicsBounds)
  , mColor(color)
  , mMouseOverColor(mouseOverColour)
  , mDragColor(dragColor)
  {
  }

  /** Shows the UI scale as a percentage next to the corner while it is dragged (EUIResizerMode::Scale only).
   * The readout stays off until this is called; the font must be one the UI has loaded. */
  void SetScaleReadoutText(const IText& text)
  {
    mReadoutText = text.WithAlign(EAlign::Center).WithVAlign(EVAlign::Middle);
    mShowsScaleReadout = true;
  }

  void SetScaleReadoutBackgroundColor(const IColor& color) { mReadoutBackgroundColor = color; }

  void Draw(IGraphics& g) override
  {
    const IColor &color = GetUI()->GetResizingInProcess() ? mDragColor : GetMouseIsOver()? mMouseOverColor : mColor;
    const IRECT& corner = mTargetRECT;

    g.FillTriangle(color, corner.L, corner.B, corner.R, corner.T, corner.R, corner.B);

    if (ScaleReadoutVisible())
      DrawScaleReadout(g);
  }

  void OnMouseDown(float x, float y, const IMouseMod& mod) override
  {
    GetUI()->StartDragResize();
    OnRescale();
    SetDirty(false);
  }
    
  void OnMouseDblClick(float x, float y, const IMouseMod& mod) override
  {
    GetUI()->Resize(static_cast<int>(mInitialGraphicsBounds.W()), static_cast<int>(mInitialGraphicsBounds.H()), 1.f);
  }

  // Sized against the draw scale, so the corner and its readout keep their size on screen.
  void OnRescale() override
  {
    float size = mSize * (1.f/GetUI()->GetDrawScale());
    IRECT corner = GetUI()->GetBounds().GetFromBRHC(size, size);
    SetTargetRECT(corner);
    SetRECT(ScaleReadoutVisible() ? corner.Union(ScaleReadoutBounds()) : corner);
  }

  void OnMouseOver(float x, float y, const IMouseMod& mod) override
  {
    if (!mMouseOver)
      mPrevCursorType = GetUI()->SetMouseCursor(ECursor::SIZENWSE);
    mMouseOver = true;
    IControl::OnMouseOver(x, y, mod);
  }

  void OnMouseOut() override
  {
    if (mMouseOver)
      GetUI()->SetMouseCursor(mPrevCursorType);
    mMouseOver = false;
    IControl::OnMouseOut();
  }
private:
  bool ScaleReadoutVisible() const
  {
    const IGraphics* pGraphics = GetUI();
    return mShowsScaleReadout && pGraphics->GetResizingInProcess() && pGraphics->GetResizerMode() == EUIResizerMode::Scale;
  }

  IText ScreenSizedReadoutText() const { return mReadoutText.WithSize(mReadoutText.mSize / GetUI()->GetDrawScale()); }

  // Left of the corner, bottom-aligned, wide enough for the widest value so it does not jitter while dragged.
  IRECT ScaleReadoutBounds() const
  {
    const IText text = ScreenSizedReadoutText();
    IRECT widest;
    GetUI()->MeasureText(text, "000.0%", widest);
    const float pad = text.mSize * 0.4f;
    const IRECT& corner = mTargetRECT;
    return IRECT(corner.L - widest.W() - 2.f * pad, corner.B - text.mSize - 2.f * pad, corner.L, corner.B);
  }

  void DrawScaleReadout(IGraphics& g) const
  {
    const IText text = ScreenSizedReadoutText();
    const IRECT box = ScaleReadoutBounds();
    WDL_String label;
    label.SetFormatted(16, "%.1f%%", GetUI()->GetDrawScale() * 100.f);
    g.FillRoundRect(mReadoutBackgroundColor, box, text.mSize * 0.3f);
    g.DrawText(text, label.Get(), box);
  }

  float mSize;
  bool mMouseOver = false;
  ECursor mPrevCursorType = ECursor::ARROW;
  IRECT mInitialGraphicsBounds;
  IColor mColor, mMouseOverColor, mDragColor;
  bool mShowsScaleReadout = false;
  IText mReadoutText;
  IColor mReadoutBackgroundColor {200, 0, 0, 0};
};

END_IGRAPHICS_NAMESPACE
END_IPLUG_NAMESPACE
