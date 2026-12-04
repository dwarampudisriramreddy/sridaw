#pragma once

#include <juce_core/juce_core.h>
#include <juce_audio_basics/juce_audio_basics.h>
#include <juce_audio_formats/juce_audio_formats.h>
#include <juce_audio_processors/juce_audio_processors.h>
#include <array>
#include <memory>
#include <vector>

//==============================================================================
// Polyphonic sample-playback synth processor for user-loaded audio files
// (.ogg, .wav, .flac, .aiff). Each MIDI channel (0..15) can hold an independent
// decoded sample pitched chromatically around its rootNote (default C4 = 60).
class SampleSynthProcessor : public juce::AudioProcessor
{
public:
    static constexpr int kMaxChannels = 16;
    static constexpr int kMaxVoices = 32;

    struct SampleData
    {
        juce::AudioBuffer<float> buffer; // always 2 channels (stereo)
        double sampleRate = 44100.0;
        int rootNote = 60;
        juce::String filePath;
    };

    SampleSynthProcessor();
    ~SampleSynthProcessor() override = default;

    bool loadSample(int channel, const juce::String& filePath, int rootNote = 60);
    void clearSample(int channel);
    bool hasSample(int channel) const;
    std::shared_ptr<const SampleData> getSampleData(int channel) const;
    void setSampleData(int channel, std::shared_ptr<const SampleData> data);

    void setChannelVolume(int channel, float volume);
    void setChannelPan(int channel, float pan);
    void setChannelMute(int channel, bool mute);
    void setChannelSolo(int channel, bool solo, bool anySoloActive);
    void setMasterGain(float gain);
    float getChannelPeakLevel(int channel) const;

    void playNote(int channel, int note, int velocity);
    void stopNote(int channel, int note);
    void allSoundsOff();

    // JUCE AudioProcessor overrides
    void prepareToPlay(double sampleRate, int samplesPerBlock) override;
    void releaseResources() override;
    void processBlock(juce::AudioBuffer<float>& buffer, juce::MidiBuffer& midiMessages) override;

    const juce::String getName() const override { return "SampleSynthProcessor"; }
    bool acceptsMidi() const override { return true; }
    bool producesMidi() const override { return false; }
    double getTailLengthSeconds() const override { return 0.0; }
    int getNumPrograms() override { return 1; }
    int getCurrentProgram() override { return 0; }
    void setCurrentProgram(int) override {}
    const juce::String getProgramName(int) override { return {}; }
    void changeProgramName(int, const juce::String&) override {}
    bool isBusesLayoutSupported(const BusesLayout&) const override { return true; }
    bool hasEditor() const override { return false; }
    juce::AudioProcessorEditor* createEditor() override { return nullptr; }
    void getStateInformation(juce::MemoryBlock&) override {}
    void setStateInformation(const void*, int) override {}

private:
    struct ChannelState
    {
        std::shared_ptr<const SampleData> sample;
        float volume = 1.0f;
        float pan = 0.0f;
        bool muted = false;
        bool solo = false;
        float peak = 0.0f;
    };

    struct Voice
    {
        bool active = false;
        int channel = 0;
        int note = 60;
        float velocity = 1.0f;
        double pos = 0.0;
        double step = 1.0;
        bool releasing = false;
        float env = 1.0f;
        float releaseStep = 0.001f;
        std::shared_ptr<const SampleData> sample;
    };

    struct PendingNoteEvent
    {
        int channel = 0;
        int note = 60;
        float velocity = 0.0f;
        bool isOn = false;
    };

    void triggerVoice(int channel, int note, float velocity);
    void releaseVoice(int channel, int note);

    juce::AudioFormatManager formatManager;
    mutable juce::SpinLock stateLock;
    std::array<ChannelState, kMaxChannels> channels;
    std::array<Voice, kMaxVoices> voices;
    std::vector<PendingNoteEvent> pendingEvents;

    double currentSampleRate = 44100.0;
    float masterGain = 0.85f;
    bool globalAnySolo = false;
};
