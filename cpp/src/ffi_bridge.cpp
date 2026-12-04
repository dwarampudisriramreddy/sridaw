// IMPORTANT: Must be defined BEFORE any JUCE header is included. On Android,
// this makes juce_core.h pull in juce_JNIHelpers_android.h so that
// JNIClassBase is visible to this translation unit.
#if JUCE_ANDROID
#ifndef JUCE_CORE_INCLUDE_JNI_HELPERS
#define JUCE_CORE_INCLUDE_JNI_HELPERS 1
#endif
#endif

#include "audio_engine.h"

#if JUCE_ANDROID
#include <jni.h>
extern "C" JNIEXPORT void JNICALL
Java_com_ram_sridaw_MainActivity_initJuceJNI(JNIEnv* env, jobject thiz, jobject context) {
    // This host app is a Flutter app, NOT a Projucer-generated app, so the JUCE
    // Java class (com/rmsl/juce/Java) that normally triggers JNI class
    // initialisation is absent from the APK. Without initialiseAllClasses(), all
    // JNIClassBase method IDs (e.g. JuceMidiSupport.getAndroidMidiDeviceManager)
    // stay null, which makes JUCE's Android MIDI manager abort with
    // "JNI DETECTED ERROR: mid == null". Replicate what juce_JavainitialiseJUCE
    // does so the embedded JUCE Java bytecode classes are resolved.
    juce::JNIClassBase::initialiseAllClasses(env, context);
    juce::Thread::initialiseJUCE(env, context);
}
#endif

#ifdef _WIN32
#define FFI_EXPORT __declspec(dllexport)
#else
#define FFI_EXPORT __attribute__((visibility("default"))) __attribute__((used))
#endif

static std::unique_ptr<AudioEngine> gAudioEngine = nullptr;

extern "C" {

FFI_EXPORT bool initJuceEngine() {
    if (!gAudioEngine) {
        gAudioEngine = std::make_unique<AudioEngine>();
    }
    return gAudioEngine->initialize();
}

FFI_EXPORT void shutdownJuceEngine() {
    if (gAudioEngine) {
        gAudioEngine->shutdown();
        gAudioEngine.reset();
    }
}

FFI_EXPORT void setEngineVolume(float volume) {
    if (gAudioEngine) gAudioEngine->setMasterVolume(volume);
}

FFI_EXPORT float getEngineVolume() {
    if (gAudioEngine) return gAudioEngine->getMasterVolume();
    return 0.0f;
}

FFI_EXPORT void setTrackVolume(int index, float volume) {
    if (gAudioEngine) gAudioEngine->setTrackVolume(index, volume);
}

FFI_EXPORT void setTrackMute(int index, bool mute) {
    if (gAudioEngine) gAudioEngine->setTrackMute(index, mute);
}

FFI_EXPORT void setTrackSolo(int index, bool solo) {
    if (gAudioEngine) gAudioEngine->setTrackSolo(index, solo);
}

FFI_EXPORT void setTrackPan(int index, float pan) {
    if (gAudioEngine) gAudioEngine->setTrackPan(index, pan);
}

FFI_EXPORT float getTrackPeakLevel(int index) {
    if (gAudioEngine) return gAudioEngine->getTrackPeakLevel(index);
    return 0.0f;
}

FFI_EXPORT void playDemo(bool play) {
    if (gAudioEngine) gAudioEngine->playDemo(play);
}

FFI_EXPORT void setPlayheadTime(double seconds) {
    if (gAudioEngine) gAudioEngine->setPlayheadTime(seconds);
}

FFI_EXPORT void allSoundsOff() {
    if (gAudioEngine) gAudioEngine->allSoundsOff();
}

FFI_EXPORT bool loadMidiFile(const char* path) {
    if (gAudioEngine && path) {
        return gAudioEngine->loadMidiFile(juce::String(path));
    }
    return false;
}

FFI_EXPORT bool loadSoundFont(const char* path) {
    if (gAudioEngine && path) {
        return gAudioEngine->loadSoundFont(juce::String(path));
    }
    return false;
}

FFI_EXPORT bool isSoundFontLoaded() {
    if (gAudioEngine) return gAudioEngine->isSoundFontLoaded();
    return false;
}

FFI_EXPORT const char* getSoundFontPath() {
    if (gAudioEngine) {
        const juce::String& p = gAudioEngine->getSoundFontPath();
        // Caller must copy; return a strdup'd buffer freed on next call.
        static juce::String lastPath;
        lastPath = p;
        return lastPath.toRawUTF8();
    }
    return "";
}

FFI_EXPORT void setTrackInstrument(int index, int program) {
    if (gAudioEngine) gAudioEngine->setTrackInstrument(index, program);
}

FFI_EXPORT void clearMidiSequence() {
    if (gAudioEngine) gAudioEngine->clearMidiSequence();
}

FFI_EXPORT void addMidiNote(int channel, int noteNumber, double startSeconds, double durationSeconds, float velocity) {
    if (gAudioEngine) gAudioEngine->addMidiNote(noteNumber, startSeconds, durationSeconds, velocity, channel);
}

FFI_EXPORT void setLoopDuration(double loopSeconds) {
    if (gAudioEngine) gAudioEngine->setLoopDuration(loopSeconds);
}

FFI_EXPORT void playPreviewNote(int channel, int noteNumber, float velocity) {
    if (gAudioEngine) gAudioEngine->playPreviewNote(channel, noteNumber, velocity);
}

FFI_EXPORT double getPlayheadTime() {
    if (gAudioEngine) return gAudioEngine->getPlayheadTime();
    return 0.0;
}

FFI_EXPORT bool loadTrackPlugin(int trackIndex, const char* pluginPath) {
    if (gAudioEngine && pluginPath) {
        return gAudioEngine->loadVstPlugin(trackIndex, juce::String(pluginPath));
    }
    return false;
}

FFI_EXPORT bool renderWav(const char* outputPath, double durationSeconds, int sampleRate) {
    if (gAudioEngine && outputPath) {
        return gAudioEngine->renderWav(juce::String(outputPath), durationSeconds, sampleRate);
    }
    return false;
}

} // extern "C"
