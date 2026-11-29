/*
 ==============================================================================

 This file is part of the iPlug 2 library. Copyright (C) the iPlug 2 developers.

 See LICENSE.txt for  more info.

 ==============================================================================
*/

/** @file
 * @brief The JACK functions RtAudio and RtMidi call, forwarded to libjack.so.0 loaded at run time.
 * A desktop without JACK (Ubuntu's default install has no libjack.so.0 on the library path) would otherwise refuse to
 * start the standalone app at all. Without the library, no client opens, so JACK is simply not offered.
 * The library is loaded on the first call, which RtAudio and RtMidi make on the main thread while they set up, so the
 * audio thread never resolves anything. It is never unloaded: JACK's own threads may still run code from it.
 */

#include <dlfcn.h>
#include <cstdarg>
#include <type_traits>

#include <jack/jack.h>
#include <jack/midiport.h>
#include <jack/ringbuffer.h>

namespace
{

struct JackFunctions
{
  JackFunctions()
  {
    void* pLib = dlopen("libjack.so.0", RTLD_NOW | RTLD_LOCAL);
    if (!pLib)
      return;

    // dlsym through the library's handle finds libjack's own definitions, never the forwarders below. A symbol an
    // older libjack lacks stays null and only its own forwarder falls back.
    auto load = [pLib](auto& pFunc, const char* name) {
      pFunc = reinterpret_cast<std::remove_reference_t<decltype(pFunc)>>(dlsym(pLib, name));
    };
    load(mActivate, "jack_activate");
    load(mClientClose, "jack_client_close");
    load(mClientOpen, "jack_client_open");
    load(mConnect, "jack_connect");
    load(mDeactivate, "jack_deactivate");
    load(mFree, "jack_free");
    load(mGetBufferSize, "jack_get_buffer_size");
    load(mGetPorts, "jack_get_ports");
    load(mGetSampleRate, "jack_get_sample_rate");
    load(mGetTime, "jack_get_time");
    load(mMidiClearBuffer, "jack_midi_clear_buffer");
    load(mMidiEventGet, "jack_midi_event_get");
    load(mMidiEventReserve, "jack_midi_event_reserve");
    load(mMidiGetEventCount, "jack_midi_get_event_count");
    load(mOnShutdown, "jack_on_shutdown");
    load(mPortByName, "jack_port_by_name");
    load(mPortGetBuffer, "jack_port_get_buffer");
    load(mPortGetLatency, "jack_port_get_latency");
    load(mPortGetLatencyRange, "jack_port_get_latency_range");
    load(mPortName, "jack_port_name");
    load(mPortRegister, "jack_port_register");
    load(mPortRename, "jack_port_rename");
    load(mPortSetName, "jack_port_set_name");
    load(mPortUnregister, "jack_port_unregister");
    load(mRingbufferCreate, "jack_ringbuffer_create");
    load(mRingbufferFree, "jack_ringbuffer_free");
    load(mRingbufferRead, "jack_ringbuffer_read");
    load(mRingbufferReadSpace, "jack_ringbuffer_read_space");
    load(mRingbufferWrite, "jack_ringbuffer_write");
    load(mSetClientRegistrationCallback, "jack_set_client_registration_callback");
    load(mSetErrorFunction, "jack_set_error_function");
    load(mSetProcessCallback, "jack_set_process_callback");
    load(mSetXrunCallback, "jack_set_xrun_callback");
  }

  decltype(&jack_activate) mActivate = nullptr;
  decltype(&jack_client_close) mClientClose = nullptr;
  decltype(&jack_client_open) mClientOpen = nullptr;
  decltype(&jack_connect) mConnect = nullptr;
  decltype(&jack_deactivate) mDeactivate = nullptr;
  decltype(&jack_free) mFree = nullptr;
  decltype(&jack_get_buffer_size) mGetBufferSize = nullptr;
  decltype(&jack_get_ports) mGetPorts = nullptr;
  decltype(&jack_get_sample_rate) mGetSampleRate = nullptr;
  decltype(&jack_get_time) mGetTime = nullptr;
  decltype(&jack_midi_clear_buffer) mMidiClearBuffer = nullptr;
  decltype(&jack_midi_event_get) mMidiEventGet = nullptr;
  decltype(&jack_midi_event_reserve) mMidiEventReserve = nullptr;
  decltype(&jack_midi_get_event_count) mMidiGetEventCount = nullptr;
  decltype(&jack_on_shutdown) mOnShutdown = nullptr;
  decltype(&jack_port_by_name) mPortByName = nullptr;
  decltype(&jack_port_get_buffer) mPortGetBuffer = nullptr;
  decltype(&jack_port_get_latency) mPortGetLatency = nullptr;
  decltype(&jack_port_get_latency_range) mPortGetLatencyRange = nullptr;
  decltype(&jack_port_name) mPortName = nullptr;
  decltype(&jack_port_register) mPortRegister = nullptr;
  decltype(&jack_port_rename) mPortRename = nullptr;
  decltype(&jack_port_set_name) mPortSetName = nullptr;
  decltype(&jack_port_unregister) mPortUnregister = nullptr;
  decltype(&jack_ringbuffer_create) mRingbufferCreate = nullptr;
  decltype(&jack_ringbuffer_free) mRingbufferFree = nullptr;
  decltype(&jack_ringbuffer_read) mRingbufferRead = nullptr;
  decltype(&jack_ringbuffer_read_space) mRingbufferReadSpace = nullptr;
  decltype(&jack_ringbuffer_write) mRingbufferWrite = nullptr;
  decltype(&jack_set_client_registration_callback) mSetClientRegistrationCallback = nullptr;
  decltype(&jack_set_error_function) mSetErrorFunction = nullptr;
  decltype(&jack_set_process_callback) mSetProcessCallback = nullptr;
  decltype(&jack_set_xrun_callback) mSetXrunCallback = nullptr;
};

const JackFunctions& Jack()
{
  static const JackFunctions sFunctions;
  return sFunctions;
}

constexpr int kNoJack = -1;

} // namespace

// Hidden, so that even an executable linked with -rdynamic never offers these to libjack or to another library that
// loads it (ALSA's JACK plug-in): their calls always reach the real JACK.
#pragma GCC visibility push(hidden)

extern "C" {

// Of the options that take an extra argument, only JackServerName is forwarded: nothing here passes JackSessionID.
jack_client_t* jack_client_open(const char* clientName, jack_options_t options, jack_status_t* pStatus, ...)
{
  const JackFunctions& jack = Jack();
  if (!jack.mClientOpen)
  {
    if (pStatus)
      *pStatus = static_cast<jack_status_t>(JackFailure | JackServerFailed);
    return nullptr;
  }
  if (!(options & JackServerName))
    return jack.mClientOpen(clientName, options, pStatus);

  va_list args;
  va_start(args, pStatus);
  const char* serverName = va_arg(args, const char*);
  va_end(args);
  return jack.mClientOpen(clientName, options, pStatus, serverName);
}

// Without libjack, RtAudio and RtMidi still set the error function and create, write and free ring buffers (null
// here); everything that takes a client or a port comes only after a client opened.

int jack_client_close(jack_client_t* pClient)
{
  const JackFunctions& jack = Jack();
  return jack.mClientClose ? jack.mClientClose(pClient) : kNoJack;
}

int jack_activate(jack_client_t* pClient)
{
  const JackFunctions& jack = Jack();
  return jack.mActivate ? jack.mActivate(pClient) : kNoJack;
}

int jack_deactivate(jack_client_t* pClient)
{
  const JackFunctions& jack = Jack();
  return jack.mDeactivate ? jack.mDeactivate(pClient) : kNoJack;
}

int jack_connect(jack_client_t* pClient, const char* sourcePort, const char* destinationPort)
{
  const JackFunctions& jack = Jack();
  return jack.mConnect ? jack.mConnect(pClient, sourcePort, destinationPort) : kNoJack;
}

void jack_free(void* pPtr)
{
  const JackFunctions& jack = Jack();
  if (jack.mFree)
    jack.mFree(pPtr);
}

jack_nframes_t jack_get_buffer_size(jack_client_t* pClient)
{
  const JackFunctions& jack = Jack();
  return jack.mGetBufferSize ? jack.mGetBufferSize(pClient) : 0;
}

jack_nframes_t jack_get_sample_rate(jack_client_t* pClient)
{
  const JackFunctions& jack = Jack();
  return jack.mGetSampleRate ? jack.mGetSampleRate(pClient) : 0;
}

const char** jack_get_ports(jack_client_t* pClient, const char* portNamePattern, const char* typeNamePattern,
                            unsigned long flags)
{
  const JackFunctions& jack = Jack();
  return jack.mGetPorts ? jack.mGetPorts(pClient, portNamePattern, typeNamePattern, flags) : nullptr;
}

jack_time_t jack_get_time()
{
  const JackFunctions& jack = Jack();
  return jack.mGetTime ? jack.mGetTime() : 0;
}

void jack_midi_clear_buffer(void* pPortBuffer)
{
  const JackFunctions& jack = Jack();
  if (jack.mMidiClearBuffer)
    jack.mMidiClearBuffer(pPortBuffer);
}

int jack_midi_event_get(jack_midi_event_t* pEvent, void* pPortBuffer, uint32_t eventIndex)
{
  const JackFunctions& jack = Jack();
  return jack.mMidiEventGet ? jack.mMidiEventGet(pEvent, pPortBuffer, eventIndex) : kNoJack;
}

jack_midi_data_t* jack_midi_event_reserve(void* pPortBuffer, jack_nframes_t time, size_t dataSize)
{
  const JackFunctions& jack = Jack();
  return jack.mMidiEventReserve ? jack.mMidiEventReserve(pPortBuffer, time, dataSize) : nullptr;
}

uint32_t jack_midi_get_event_count(void* pPortBuffer)
{
  const JackFunctions& jack = Jack();
  return jack.mMidiGetEventCount ? jack.mMidiGetEventCount(pPortBuffer) : 0;
}

void jack_on_shutdown(jack_client_t* pClient, JackShutdownCallback shutdownCallback, void* pArg)
{
  const JackFunctions& jack = Jack();
  if (jack.mOnShutdown)
    jack.mOnShutdown(pClient, shutdownCallback, pArg);
}

jack_port_t* jack_port_by_name(jack_client_t* pClient, const char* portName)
{
  const JackFunctions& jack = Jack();
  return jack.mPortByName ? jack.mPortByName(pClient, portName) : nullptr;
}

void* jack_port_get_buffer(jack_port_t* pPort, jack_nframes_t nFrames)
{
  const JackFunctions& jack = Jack();
  return jack.mPortGetBuffer ? jack.mPortGetBuffer(pPort, nFrames) : nullptr;
}

jack_nframes_t jack_port_get_latency(jack_port_t* pPort)
{
  const JackFunctions& jack = Jack();
  return jack.mPortGetLatency ? jack.mPortGetLatency(pPort) : 0;
}

void jack_port_get_latency_range(jack_port_t* pPort, jack_latency_callback_mode_t mode, jack_latency_range_t* pRange)
{
  const JackFunctions& jack = Jack();
  if (jack.mPortGetLatencyRange)
    jack.mPortGetLatencyRange(pPort, mode, pRange);
  else if (pRange)
    *pRange = {};
}

const char* jack_port_name(const jack_port_t* pPort)
{
  const JackFunctions& jack = Jack();
  return jack.mPortName ? jack.mPortName(pPort) : "";
}

jack_port_t* jack_port_register(jack_client_t* pClient, const char* portName, const char* portType,
                                unsigned long flags, unsigned long bufferSize)
{
  const JackFunctions& jack = Jack();
  return jack.mPortRegister ? jack.mPortRegister(pClient, portName, portType, flags, bufferSize) : nullptr;
}

int jack_port_rename(jack_client_t* pClient, jack_port_t* pPort, const char* portName)
{
  const JackFunctions& jack = Jack();
  return jack.mPortRename ? jack.mPortRename(pClient, pPort, portName) : kNoJack;
}

int jack_port_set_name(jack_port_t* pPort, const char* portName)
{
  const JackFunctions& jack = Jack();
  return jack.mPortSetName ? jack.mPortSetName(pPort, portName) : kNoJack;
}

int jack_port_unregister(jack_client_t* pClient, jack_port_t* pPort)
{
  const JackFunctions& jack = Jack();
  return jack.mPortUnregister ? jack.mPortUnregister(pClient, pPort) : kNoJack;
}

jack_ringbuffer_t* jack_ringbuffer_create(size_t size)
{
  const JackFunctions& jack = Jack();
  return jack.mRingbufferCreate ? jack.mRingbufferCreate(size) : nullptr;
}

void jack_ringbuffer_free(jack_ringbuffer_t* pRingbuffer)
{
  const JackFunctions& jack = Jack();
  if (jack.mRingbufferFree && pRingbuffer)
    jack.mRingbufferFree(pRingbuffer);
}

size_t jack_ringbuffer_read(jack_ringbuffer_t* pRingbuffer, char* pDest, size_t count)
{
  const JackFunctions& jack = Jack();
  return jack.mRingbufferRead && pRingbuffer ? jack.mRingbufferRead(pRingbuffer, pDest, count) : 0;
}

size_t jack_ringbuffer_read_space(const jack_ringbuffer_t* pRingbuffer)
{
  const JackFunctions& jack = Jack();
  return jack.mRingbufferReadSpace && pRingbuffer ? jack.mRingbufferReadSpace(pRingbuffer) : 0;
}

size_t jack_ringbuffer_write(jack_ringbuffer_t* pRingbuffer, const char* pSrc, size_t count)
{
  const JackFunctions& jack = Jack();
  return jack.mRingbufferWrite && pRingbuffer ? jack.mRingbufferWrite(pRingbuffer, pSrc, count) : 0;
}

int jack_set_client_registration_callback(jack_client_t* pClient, JackClientRegistrationCallback callback, void* pArg)
{
  const JackFunctions& jack = Jack();
  return jack.mSetClientRegistrationCallback ? jack.mSetClientRegistrationCallback(pClient, callback, pArg) : kNoJack;
}

void jack_set_error_function(void (*pFunc)(const char*))
{
  const JackFunctions& jack = Jack();
  if (jack.mSetErrorFunction)
    jack.mSetErrorFunction(pFunc);
}

int jack_set_process_callback(jack_client_t* pClient, JackProcessCallback callback, void* pArg)
{
  const JackFunctions& jack = Jack();
  return jack.mSetProcessCallback ? jack.mSetProcessCallback(pClient, callback, pArg) : kNoJack;
}

int jack_set_xrun_callback(jack_client_t* pClient, JackXRunCallback callback, void* pArg)
{
  const JackFunctions& jack = Jack();
  return jack.mSetXrunCallback ? jack.mSetXrunCallback(pClient, callback, pArg) : kNoJack;
}

} // extern "C"

#pragma GCC visibility pop
