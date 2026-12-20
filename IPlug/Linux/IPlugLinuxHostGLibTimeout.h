/*
 ==============================================================================

 This file is part of the iPlug 2 library. Copyright (C) the iPlug 2 developers.

 See LICENSE.txt for  more info.

 ==============================================================================
*/

#pragma once

/** @file
 * @brief A timeout on the host process's default GLib main context, for the time a host may run a nested loop that
 * iterates that context but not the run loop it gave the plug-in. REAPER's VST3 parameter menu is one: SWELL's
 * menu loop iterates the default context and runs SWELL timers, but not the host's IRunLoop.
 *
 * GLib is looked up in the process, never linked or loaded by the plug-in: in a host without it, Start() does
 * nothing. Start and stop it on one thread; a host that iterates the default context on another gets no callbacks.
 */

#include <dlfcn.h>

#include <functional>

#include "IPlugLinuxHostLoop.h"

BEGIN_IPLUG_NAMESPACE

class HostGLibTimeout
{
public:
  HostGLibTimeout() = default;
  ~HostGLibTimeout() { Stop(); }
  HostGLibTimeout(const HostGLibTimeout&) = delete;
  HostGLibTimeout& operator=(const HostGLibTimeout&) = delete;

  /** Each call comes intervalMs after the previous one ended. */
  void Start(uint32_t intervalMs, std::function<void()> func)
  {
    Stop();
    const GLib& glib = GetGLib();
    if (!glib.pTimeoutAdd)
      return;
    mFunc = std::move(func);
    mIntervalMs = intervalMs;
    mThread = HostLoopThreadId();
    mSourceId = glib.pTimeoutAdd(intervalMs, OnTimeout, this);
  }

  void Stop()
  {
    if (mSourceId)
      GetGLib().pSourceRemove(mSourceId);
    mSourceId = 0;
  }

private:
  using GSourceFunc = int (*)(void* pData);
  using TimeoutAddFunc = unsigned (*)(unsigned intervalMs, GSourceFunc func, void* pData);
  using SourceRemoveFunc = int (*)(unsigned sourceId);
  static constexpr int kRemove = 0;
  static constexpr int kContinue = 1;

  struct GLib
  {
    TimeoutAddFunc pTimeoutAdd = nullptr;
    SourceRemoveFunc pSourceRemove = nullptr;
  };

  /** Looked up again until found: a host may load GLib after the plug-in. The handle is kept, as GLib never unloads. */
  static const GLib& GetGLib()
  {
    static GLib sGLib;
    if (!sGLib.pTimeoutAdd)
    {
      if (void* pLib = dlopen("libglib-2.0.so.0", RTLD_NOW | RTLD_NOLOAD))
      {
        auto pTimeoutAdd = reinterpret_cast<TimeoutAddFunc>(dlsym(pLib, "g_timeout_add"));
        auto pSourceRemove = reinterpret_cast<SourceRemoveFunc>(dlsym(pLib, "g_source_remove"));
        if (pTimeoutAdd && pSourceRemove)
          sGLib = { pTimeoutAdd, pSourceRemove };
        else
          dlclose(pLib);
      }
    }
    return sGLib;
  }

  // Each callback schedules the next one a full interval after it ends. A repeating source would be ready again at
  // once whenever a callback takes longer than the interval, and a host loop that iterates the context until nothing
  // is ready (SWELL's) would then never get back to its own timers: its menu would stop closing.
  // On another thread the members belong to the starting one, which may be stopping the source right now.
  static int OnTimeout(void* pData)
  {
    auto* pTimeout = static_cast<HostGLibTimeout*>(pData);
    if (HostLoopThreadId() != pTimeout->mThread)
      return kContinue;
    pTimeout->mFunc();
    pTimeout->mSourceId = GetGLib().pTimeoutAdd(pTimeout->mIntervalMs, OnTimeout, pTimeout);
    return kRemove;
  }

  std::function<void()> mFunc;
  uint32_t mIntervalMs = 0;
  unsigned mSourceId = 0;
  long mThread = 0;
};

END_IPLUG_NAMESPACE
