#include "sample_synth_processor.h"
#include <algorithm>
#include <cmath>
#include <iostream>

SampleSynthProcessor::SampleSynthProcessor()
    : AudioProcessor(BusesProperties().withOutput("Output", juce::AudioChannelSet::stereo(), true))
{
    formatManager.registerBasicFormats(); // WAV, AIFF, FLAC, OggVorbis
}

bool SampleSynthProcessor::loadSample(int channel, const juce::String& filePath, int rootNote)
{
    if (channel < 0 || channel >= kMaxChannels) return false;

    juce::File file(filePath);
    if (!file.existsAsFile()) {
        std::cerr << "[SriDAW] Sample file not found: " << filePath.toStdString() << std::endl;
        return false;
    }

    std::unique_ptr<juce::AudioFormatReader> reader(formatManager.createReaderFor(file));
    if (!reader) {
        std::cerr << "[SriDAW] Unsupported or unreadable audio file: "
                  << filePath.toStdString() << std::endl;
        return false;
    }

    const int numFrames = static_cast<int>(juce::jmin<juce::int64>(reader->lengthInSamples, 44100 * 120));
    if (numFrames <= 0) return false;

    const int srcChannels = static_cast<int>(reader->numChannels);
    juce::AudioBuffer<float> raw(juce::jmax(1, srcChannels), numFrames);
    if (!reader->read(&raw, 0, numFrames, 0, true, srcChannels > 1)) {
        return false;
    }

    auto data = std::make_shared<SampleData>();
    data->sampleRate = reader->sampleRate > 0.0 ? reader->sampleRate : 44100.0;
    data->rootNote = juce::jlimit(0, 127, rootNote);
    data->filePath = filePath;
    data->buffer.setSize(2, numFrames);

    if (srcChannels >= 2) {
        data->buffer.copyFrom(0, 0, raw, 0, 0, numFrames);
        data->buffer.copyFrom(1, 0, raw, 1, 0, numFrames);
    } else {
        data->buffer.copyFrom(0, 0, raw, 0, 0, numFrames);
        data->buffer.copyFrom(1, 0, raw, 0, 0, numFrames);
    }

    {
        const juce::SpinLock::ScopedLockType lock(stateLock);
        channels[channel].sample = std::move(data);
        for (auto& v : voices) {
            if (v.active && v.channel == channel) {
                v.active = false;
                v.sample.reset();
            }
        }
    }

    std::cerr << "[SriDAW] Loaded sample on channel " << channel << ": "
              << filePath.toStdString() << " (" << numFrames << " frames @ "
              << reader->sampleRate << " Hz)" << std::endl;
    return true;
}

void SampleSynthProcessor::clearSample(int channel)
{
    if (channel < 0 || channel >= kMaxChannels) return;
    const juce::SpinLock::ScopedLockType lock(stateLock);
    channels[channel].sample.reset();
    for (auto& v : voices) {
        if (v.active && v.channel == channel) {
            v.active = false;
            v.sample.reset();
        }
    }
}

bool SampleSynthProcessor::hasSample(int channel) const
{
    if (channel < 0 || channel >= kMaxChannels) return false;
    const juce::SpinLock::ScopedLockType lock(stateLock);
    return channels[channel].sample != nullptr;
}

std::shared_ptr<const SampleSynthProcessor::SampleData> SampleSynthProcessor::getSampleData(int channel) const
{
    if (channel < 0 || channel >= kMaxChannels) return nullptr;
    const juce::SpinLock::ScopedLockType lock(stateLock);
    return channels[channel].sample;
}

void SampleSynthProcessor::setSampleData(int channel, std::shared_ptr<const SampleData> data)
{
    if (channel < 0 || channel >= kMaxChannels) return;
    const juce::SpinLock::ScopedLockType lock(stateLock);
    channels[channel].sample = std::move(data);
}

void SampleSynthProcessor::setChannelVolume(int channel, float volume)
{
    if (channel < 0 || channel >= kMaxChannels) return;
    const juce::SpinLock::ScopedLockType lock(stateLock);
    channels[channel].volume = juce::jlimit(0.0f, 1.5f, volume);
}

void SampleSynthProcessor::setChannelPan(int channel, float pan)
{
    if (channel < 0 || channel >= kMaxChannels) return;
    const juce::SpinLock::ScopedLockType lock(stateLock);
    channels[channel].pan = juce::jlimit(-1.0f, 1.0f, pan);
}

void SampleSynthProcessor::setChannelMute(int channel, bool mute)
{
    if (channel < 0 || channel >= kMaxChannels) return;
    const juce::SpinLock::ScopedLockType lock(stateLock);
    channels[channel].muted = mute;
}

void SampleSynthProcessor::setChannelSolo(int channel, bool solo, bool anySoloActive)
{
    if (channel < 0 || channel >= kMaxChannels) return;
    const juce::SpinLock::ScopedLockType lock(stateLock);
    channels[channel].solo = solo;
    globalAnySolo = anySoloActive;
    if (!globalAnySolo) {
        for (const auto& ch : channels) {
            if (ch.solo) {
                globalAnySolo = true;
                break;
            }
        }
    }
}

void SampleSynthProcessor::setMasterGain(float gain)
{
    const juce::SpinLock::ScopedLockType lock(stateLock);
    masterGain = juce::jlimit(0.0f, 1.5f, gain);
}

float SampleSynthProcessor::getChannelPeakLevel(int channel) const
{
    if (channel < 0 || channel >= kMaxChannels) return 0.0f;
    const juce::SpinLock::ScopedLockType lock(stateLock);
    return channels[channel].peak;
}

void SampleSynthProcessor::playNote(int channel, int note, int velocity)
{
    if (channel < 0 || channel >= kMaxChannels) return;
    const juce::SpinLock::ScopedLockType lock(stateLock);
    if (!channels[channel].sample) return;
    if (velocity <= 0) {
        pendingEvents.push_back({ channel, note, 0.0f, false });
    } else {
        pendingEvents.push_back({ channel, note, juce::jlimit(1, 127, velocity) / 127.0f, true });
    }
}

void SampleSynthProcessor::stopNote(int channel, int note)
{
    if (channel < 0 || channel >= kMaxChannels) return;
    const juce::SpinLock::ScopedLockType lock(stateLock);
    pendingEvents.push_back({ channel, note, 0.0f, false });
}

void SampleSynthProcessor::allSoundsOff()
{
    const juce::SpinLock::ScopedLockType lock(stateLock);
    pendingEvents.clear();
    for (auto& v : voices) {
        v.active = false;
        v.sample.reset();
    }
}

void SampleSynthProcessor::prepareToPlay(double sampleRate, int)
{
    currentSampleRate = sampleRate > 0.0 ? sampleRate : 44100.0;
}

void SampleSynthProcessor::releaseResources()
{
    allSoundsOff();
}

void SampleSynthProcessor::triggerVoice(int channel, int note, float velocity)
{
    if (channel < 0 || channel >= kMaxChannels) return;
    const auto sample = channels[channel].sample;
    if (!sample || sample->buffer.getNumSamples() <= 0) return;

    Voice* slot = nullptr;
    for (auto& v : voices) {
        if (!v.active) {
            slot = &v;
            break;
        }
    }
    if (!slot) {
        // Prefer stealing a releasing voice, otherwise the oldest voice at slot 0.
        slot = &voices[0];
        for (auto& v : voices) {
            if (v.releasing) {
                slot = &v;
                break;
            }
        }
    }

    const double pitchFactor = std::pow(2.0, (note - sample->rootNote) / 12.0);
    slot->active = true;
    slot->channel = channel;
    slot->note = note;
    slot->velocity = juce::jlimit(0.01f, 1.0f, velocity);
    slot->pos = 0.0;
    slot->step = (sample->sampleRate / currentSampleRate) * pitchFactor;
    slot->releasing = false;
    slot->env = 1.0f;
    slot->releaseStep = 1.0f / std::max(1.0f, static_cast<float>(currentSampleRate * 0.06));
    slot->sample = sample;
}

void SampleSynthProcessor::releaseVoice(int channel, int note)
{
    for (auto& v : voices) {
        if (v.active && !v.releasing && v.channel == channel && v.note == note) {
            v.releasing = true;
        }
    }
}

void SampleSynthProcessor::processBlock(juce::AudioBuffer<float>& buffer, juce::MidiBuffer& midiMessages)
{
    buffer.clear();
    const int numSamples = buffer.getNumSamples();
    const int numOutCh = buffer.getNumChannels();
    if (numSamples <= 0 || numOutCh <= 0) return;

    std::vector<PendingNoteEvent> localEvents;
    float localMaster = 0.85f;
    bool anySolo = false;
    std::array<float, kMaxChannels> chVol{};
    std::array<float, kMaxChannels> chPan{};
    std::array<bool, kMaxChannels> chMuted{};
    std::array<bool, kMaxChannels> chSolo{};

    {
        const juce::SpinLock::ScopedLockType lock(stateLock);
        localEvents.swap(pendingEvents);
        localMaster = masterGain;
        anySolo = globalAnySolo;
        for (int c = 0; c < kMaxChannels; ++c) {
            chVol[c] = channels[c].volume;
            chPan[c] = channels[c].pan;
            chMuted[c] = channels[c].muted;
            chSolo[c] = channels[c].solo;
            channels[c].peak = 0.0f;
        }

        for (const auto& evt : localEvents) {
            if (evt.isOn) {
                triggerVoice(evt.channel, evt.note, evt.velocity);
            } else {
                releaseVoice(evt.channel, evt.note);
            }
        }
        for (const auto metadata : midiMessages) {
            const auto msg = metadata.getMessage();
            const int ch = msg.getChannel() - 1;
            if (ch < 0 || ch >= kMaxChannels || !channels[ch].sample) continue;
            if (msg.isNoteOn()) {
                triggerVoice(ch, msg.getNoteNumber(), msg.getFloatVelocity());
            } else if (msg.isNoteOff()) {
                releaseVoice(ch, msg.getNoteNumber());
            }
        }
    }

    float* outL = buffer.getWritePointer(0);
    float* outR = numOutCh >= 2 ? buffer.getWritePointer(1) : nullptr;
    std::array<float, kMaxChannels> peaks{};

    for (auto& v : voices) {
        if (!v.active || !v.sample) continue;

        const int ch = v.channel;
        const bool muted = chMuted[ch] || (anySolo && !chSolo[ch]);
        const float gain = muted ? 0.0f : (chVol[ch] * localMaster * v.velocity);
        const float angle = (chPan[ch] + 1.0f) * 0.78539816339f; // (pan+1) * pi/4
        const float gainL = gain * std::cos(angle);
        const float gainR = gain * std::sin(angle);

        const auto& sBuf = v.sample->buffer;
        const int sLen = sBuf.getNumSamples();
        const float* srcL = sBuf.getReadPointer(0);
        const float* srcR = sBuf.getNumChannels() > 1 ? sBuf.getReadPointer(1) : srcL;

        for (int i = 0; i < numSamples; ++i) {
            const int idx0 = static_cast<int>(v.pos);
            if (idx0 >= sLen) {
                v.active = false;
                v.sample.reset();
                break;
            }
            const int idx1 = idx0 + 1 < sLen ? idx0 + 1 : idx0;
            const float frac = static_cast<float>(v.pos - idx0);
            const float sL = srcL[idx0] + (srcL[idx1] - srcL[idx0]) * frac;
            const float sR = srcR[idx0] + (srcR[idx1] - srcR[idx0]) * frac;

            const float e = v.env;
            const float lVal = sL * gainL * e;
            const float rVal = sR * gainR * e;
            outL[i] += lVal;
            if (outR) outR[i] += rVal;

            peaks[ch] = std::max(peaks[ch], std::max(std::abs(lVal), std::abs(rVal)));

            v.pos += v.step;
            if (v.releasing) {
                v.env -= v.releaseStep;
                if (v.env <= 0.0f) {
                    v.active = false;
                    v.sample.reset();
                    break;
                }
            }
        }
    }

    {
        const juce::SpinLock::ScopedLockType lock(stateLock);
        for (int c = 0; c < kMaxChannels; ++c) {
            channels[c].peak = peaks[c];
        }
    }
}
