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

    // dlsym through the library's handle finds libjack's own definitions, never the forwarders below.
    auto load = [pLib](auto& pFunc, const char* name) {
      pFunc = reinterpret_cast<std::remove_reference_t<decltype(pFunc)>>(dlsym(pLib, name));
    };
    load(activate, "jack_activate");
    load(clientClose, "jack_client_close");
    load(clientOpen, "jack_client_open");
    load(connect, "jack_connect");
    load(deactivate, "jack_deactivate");
    load(free, "jack_free");
    load(getBufferSize, "jack_get_buffer_size");
    load(getPorts, "jack_get_ports");
    load(getSampleRate, "jack_get_sample_rate");
    load(getTime, "jack_get_time");
    load(midiClearBuffer, "jack_midi_clear_buffer");
    load(midiEventGet, "jack_midi_event_get");
    load(midiEventReserve, "jack_midi_event_reserve");
    load(midiGetEventCount, "jack_midi_get_event_count");
    load(onShutdown, "jack_on_shutdown");
    load(portByName, "jack_port_by_name");
    load(portGetBuffer, "jack_port_get_buffer");
    load(portGetLatency, "jack_port_get_latency");
    load(portGetLatencyRange, "jack_port_get_latency_range");
    load(portName, "jack_port_name");
    load(portRegister, "jack_port_register");
    load(portRename, "jack_port_rename");
    load(portSetName, "jack_port_set_name");
    load(portUnregister, "jack_port_unregister");
    load(ringbufferCreate, "jack_ringbuffer_create");
    load(ringbufferFree, "jack_ringbuffer_free");
    load(ringbufferRead, "jack_ringbuffer_read");
    load(ringbufferReadSpace, "jack_ringbuffer_read_space");
    load(ringbufferWrite, "jack_ringbuffer_write");
    load(setClientRegistrationCallback, "jack_set_client_registration_callback");
    load(setErrorFunction, "jack_set_error_function");
    load(setProcessCallback, "jack_set_process_callback");
    load(setXrunCallback, "jack_set_xrun_callback");
  }

  decltype(&jack_activate) activate = nullptr;
  decltype(&jack_client_close) clientClose = nullptr;
  decltype(&jack_client_open) clientOpen = nullptr;
  decltype(&jack_connect) connect = nullptr;
  decltype(&jack_deactivate) deactivate = nullptr;
  decltype(&jack_free) free = nullptr;
  decltype(&jack_get_buffer_size) getBufferSize = nullptr;
  decltype(&jack_get_ports) getPorts = nullptr;
  decltype(&jack_get_sample_rate) getSampleRate = nullptr;
  decltype(&jack_get_time) getTime = nullptr;
  decltype(&jack_midi_clear_buffer) midiClearBuffer = nullptr;
  decltype(&jack_midi_event_get) midiEventGet = nullptr;
  decltype(&jack_midi_event_reserve) midiEventReserve = nullptr;
  decltype(&jack_midi_get_event_count) midiGetEventCount = nullptr;
  decltype(&jack_on_shutdown) onShutdown = nullptr;
  decltype(&jack_port_by_name) portByName = nullptr;
  decltype(&jack_port_get_buffer) portGetBuffer = nullptr;
  decltype(&jack_port_get_latency) portGetLatency = nullptr;
  decltype(&jack_port_get_latency_range) portGetLatencyRange = nullptr;
  decltype(&jack_port_name) portName = nullptr;
  decltype(&jack_port_register) portRegister = nullptr;
  decltype(&jack_port_rename) portRename = nullptr;
  decltype(&jack_port_set_name) portSetName = nullptr;
  decltype(&jack_port_unregister) portUnregister = nullptr;
  decltype(&jack_ringbuffer_create) ringbufferCreate = nullptr;
  decltype(&jack_ringbuffer_free) ringbufferFree = nullptr;
  decltype(&jack_ringbuffer_read) ringbufferRead = nullptr;
  decltype(&jack_ringbuffer_read_space) ringbufferReadSpace = nullptr;
  decltype(&jack_ringbuffer_write) ringbufferWrite = nullptr;
  decltype(&jack_set_client_registration_callback) setClientRegistrationCallback = nullptr;
  decltype(&jack_set_error_function) setErrorFunction = nullptr;
  decltype(&jack_set_process_callback) setProcessCallback = nullptr;
  decltype(&jack_set_xrun_callback) setXrunCallback = nullptr;
};

const JackFunctions& Jack()
{
  static const JackFunctions sFunctions;
  return sFunctions;
}

constexpr int kNoJack = -1;

} // namespace

extern "C" {

jack_client_t* jack_client_open(const char* clientName, jack_options_t options, jack_status_t* pStatus, ...)
{
  if (!Jack().clientOpen)
  {
    if (pStatus)
      *pStatus = static_cast<jack_status_t>(JackFailure | JackServerFailed);
    return nullptr;
  }
  if (!(options & JackServerName))
    return Jack().clientOpen(clientName, options, pStatus);

  va_list args;
  va_start(args, pStatus);
  const char* serverName = va_arg(args, const char*);
  va_end(args);
  return Jack().clientOpen(clientName, options, pStatus, serverName);
}

// Without libjack no client exists, so the calls below that take a client, a port or a buffer are not reached; their
// fallbacks only keep a misbehaving caller from crashing.

int jack_client_close(jack_client_t* pClient)
{
  return Jack().clientClose ? Jack().clientClose(pClient) : kNoJack;
}

int jack_activate(jack_client_t* pClient)
{
  return Jack().activate ? Jack().activate(pClient) : kNoJack;
}

int jack_deactivate(jack_client_t* pClient)
{
  return Jack().deactivate ? Jack().deactivate(pClient) : kNoJack;
}

int jack_connect(jack_client_t* pClient, const char* sourcePort, const char* destinationPort)
{
  return Jack().connect ? Jack().connect(pClient, sourcePort, destinationPort) : kNoJack;
}

void jack_free(void* ptr)
{
  if (Jack().free)
    Jack().free(ptr);
}

jack_nframes_t jack_get_buffer_size(jack_client_t* pClient)
{
  return Jack().getBufferSize ? Jack().getBufferSize(pClient) : 0;
}

jack_nframes_t jack_get_sample_rate(jack_client_t* pClient)
{
  return Jack().getSampleRate ? Jack().getSampleRate(pClient) : 0;
}

const char** jack_get_ports(jack_client_t* pClient, const char* portNamePattern, const char* typeNamePattern,
                            unsigned long flags)
{
  return Jack().getPorts ? Jack().getPorts(pClient, portNamePattern, typeNamePattern, flags) : nullptr;
}

jack_time_t jack_get_time()
{
  return Jack().getTime ? Jack().getTime() : 0;
}

void jack_midi_clear_buffer(void* pPortBuffer)
{
  if (Jack().midiClearBuffer)
    Jack().midiClearBuffer(pPortBuffer);
}

int jack_midi_event_get(jack_midi_event_t* pEvent, void* pPortBuffer, uint32_t eventIndex)
{
  return Jack().midiEventGet ? Jack().midiEventGet(pEvent, pPortBuffer, eventIndex) : kNoJack;
}

jack_midi_data_t* jack_midi_event_reserve(void* pPortBuffer, jack_nframes_t time, size_t dataSize)
{
  return Jack().midiEventReserve ? Jack().midiEventReserve(pPortBuffer, time, dataSize) : nullptr;
}

uint32_t jack_midi_get_event_count(void* pPortBuffer)
{
  return Jack().midiGetEventCount ? Jack().midiGetEventCount(pPortBuffer) : 0;
}

void jack_on_shutdown(jack_client_t* pClient, JackShutdownCallback shutdownCallback, void* pArg)
{
  if (Jack().onShutdown)
    Jack().onShutdown(pClient, shutdownCallback, pArg);
}

jack_port_t* jack_port_by_name(jack_client_t* pClient, const char* portName)
{
  return Jack().portByName ? Jack().portByName(pClient, portName) : nullptr;
}

void* jack_port_get_buffer(jack_port_t* pPort, jack_nframes_t nFrames)
{
  return Jack().portGetBuffer ? Jack().portGetBuffer(pPort, nFrames) : nullptr;
}

jack_nframes_t jack_port_get_latency(jack_port_t* pPort)
{
  return Jack().portGetLatency ? Jack().portGetLatency(pPort) : 0;
}

void jack_port_get_latency_range(jack_port_t* pPort, jack_latency_callback_mode_t mode, jack_latency_range_t* pRange)
{
  if (Jack().portGetLatencyRange)
    Jack().portGetLatencyRange(pPort, mode, pRange);
  else if (pRange)
    *pRange = {};
}

const char* jack_port_name(const jack_port_t* pPort)
{
  return Jack().portName ? Jack().portName(pPort) : "";
}

jack_port_t* jack_port_register(jack_client_t* pClient, const char* portName, const char* portType,
                                unsigned long flags, unsigned long bufferSize)
{
  return Jack().portRegister ? Jack().portRegister(pClient, portName, portType, flags, bufferSize) : nullptr;
}

int jack_port_rename(jack_client_t* pClient, jack_port_t* pPort, const char* portName)
{
  return Jack().portRename ? Jack().portRename(pClient, pPort, portName) : kNoJack;
}

int jack_port_set_name(jack_port_t* pPort, const char* portName)
{
  return Jack().portSetName ? Jack().portSetName(pPort, portName) : kNoJack;
}

int jack_port_unregister(jack_client_t* pClient, jack_port_t* pPort)
{
  return Jack().portUnregister ? Jack().portUnregister(pClient, pPort) : kNoJack;
}

jack_ringbuffer_t* jack_ringbuffer_create(size_t size)
{
  return Jack().ringbufferCreate ? Jack().ringbufferCreate(size) : nullptr;
}

void jack_ringbuffer_free(jack_ringbuffer_t* pRingbuffer)
{
  if (Jack().ringbufferFree && pRingbuffer)
    Jack().ringbufferFree(pRingbuffer);
}

size_t jack_ringbuffer_read(jack_ringbuffer_t* pRingbuffer, char* pDest, size_t count)
{
  return Jack().ringbufferRead && pRingbuffer ? Jack().ringbufferRead(pRingbuffer, pDest, count) : 0;
}

size_t jack_ringbuffer_read_space(const jack_ringbuffer_t* pRingbuffer)
{
  return Jack().ringbufferReadSpace && pRingbuffer ? Jack().ringbufferReadSpace(pRingbuffer) : 0;
}

size_t jack_ringbuffer_write(jack_ringbuffer_t* pRingbuffer, const char* pSrc, size_t count)
{
  return Jack().ringbufferWrite && pRingbuffer ? Jack().ringbufferWrite(pRingbuffer, pSrc, count) : 0;
}

int jack_set_client_registration_callback(jack_client_t* pClient, JackClientRegistrationCallback callback, void* pArg)
{
  return Jack().setClientRegistrationCallback ? Jack().setClientRegistrationCallback(pClient, callback, pArg) : kNoJack;
}

void jack_set_error_function(void (*pFunc)(const char*))
{
  if (Jack().setErrorFunction)
    Jack().setErrorFunction(pFunc);
}

int jack_set_process_callback(jack_client_t* pClient, JackProcessCallback callback, void* pArg)
{
  return Jack().setProcessCallback ? Jack().setProcessCallback(pClient, callback, pArg) : kNoJack;
}

int jack_set_xrun_callback(jack_client_t* pClient, JackXRunCallback callback, void* pArg)
{
  return Jack().setXrunCallback ? Jack().setXrunCallback(pClient, callback, pArg) : kNoJack;
}

} // extern "C"
