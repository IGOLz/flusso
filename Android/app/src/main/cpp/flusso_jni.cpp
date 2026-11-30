// JNI bridge to transcribe.cpp (Handy's engine), the same library and
// models the Mac app uses. Every call comes from one Kotlin thread
// (Engine's executor), so no locking here.
#include <jni.h>
#include <android/log.h>
#include <sys/auxv.h>
#include <asm/hwcap.h>
#include <algorithm>
#include <cstring>
#include <new>
#include <string>
#include <vector>

#include "transcribe.h"
#include "transcribe/vad.h"

#define LOG_TAG "FlussoEngine"
#define LOGI(...) __android_log_print(ANDROID_LOG_INFO, LOG_TAG, __VA_ARGS__)
#define LOGE(...) __android_log_print(ANDROID_LOG_ERROR, LOG_TAG, __VA_ARGS__)

static void log_callback(transcribe_log_level level, const char *message, void *) {
    if (level == TRANSCRIBE_LOG_LEVEL_ERROR && message) LOGE("%s", message);
}

static void throw_engine(JNIEnv *env, const std::string &message) {
    jclass cls = env->FindClass("java/lang/IllegalStateException");
    if (cls) env->ThrowNew(cls, message.c_str());
}

static void init_once() {
    static bool initialized = false;
    if (initialized) return;
    transcribe_log_set(log_callback, nullptr);
    transcribe_init_backends_default();
    initialized = true;
}

/**
 * The CPU kernels are built for ARMv8.2 with dot product and FP16 (every
 * mainstream phone core since 2018: Cortex-A55/A75 and later). Older cores
 * (Cortex-A53/A73) would crash on the first matrix multiplication, so the
 * app checks this before loading the model.
 */
extern "C" JNIEXPORT jboolean JNICALL
Java_dev_igol_flusso_Engine_nativeCpuSupported(JNIEnv *, jclass) {
    unsigned long hwcap = getauxval(AT_HWCAP);
    bool dotprod = (hwcap & HWCAP_ASIMDDP) != 0;
    bool fp16 = (hwcap & HWCAP_FPHP) != 0 && (hwcap & HWCAP_ASIMDHP) != 0;
    return dotprod && fp16 ? JNI_TRUE : JNI_FALSE;
}

extern "C" JNIEXPORT jlong JNICALL
Java_dev_igol_flusso_Engine_nativeOpen(JNIEnv *env, jclass, jstring jpath, jint threads) {
    init_once();
    const char *path = env->GetStringUTFChars(jpath, nullptr);
    if (!path) return 0; // OutOfMemoryError pending
    transcribe_session_params params;
    transcribe_session_params_init(&params);
    params.n_threads = threads;
    transcribe_session *session = nullptr;
    transcribe_status status = transcribe_open(path, nullptr, &params, &session);
    env->ReleaseStringUTFChars(jpath, path);
    if (status != TRANSCRIBE_OK || !session) {
        throw_engine(env, std::string("Couldn't load the model: ") + transcribe_status_string(status));
        return 0;
    }
    LOGI("Model loaded on %s with %d threads",
         transcribe_model_backend(transcribe_get_model(session)), threads);
    return reinterpret_cast<jlong>(session);
}

/** The transcript as UTF-8 bytes (decoded in Kotlin: JNI strings use modified UTF-8). */
extern "C" JNIEXPORT jbyteArray JNICALL
Java_dev_igol_flusso_Engine_nativeTranscribe(JNIEnv *env, jclass, jlong handle, jfloatArray jsamples) {
    auto *session = reinterpret_cast<transcribe_session *>(handle);
    if (!session) {
        throw_engine(env, "No model loaded");
        return nullptr;
    }
    jsize count = env->GetArrayLength(jsamples);
    if (count == 0) return env->NewByteArray(0);
    jfloat *pcm = env->GetFloatArrayElements(jsamples, nullptr);
    if (!pcm) return nullptr; // OutOfMemoryError pending
    transcribe_run_params params;
    transcribe_run_params_init(&params);  // language NULL: automatic detection
    transcribe_status status = transcribe_run(session, pcm, count, &params);
    env->ReleaseFloatArrayElements(jsamples, pcm, JNI_ABORT);
    if (status != TRANSCRIBE_OK) {
        throw_engine(env, std::string("Transcription failed: ") + transcribe_status_string(status));
        return nullptr;
    }
    const char *text = transcribe_full_text(session);
    const jsize length = text ? static_cast<jsize>(strlen(text)) : 0;
    jbyteArray bytes = env->NewByteArray(length);
    if (bytes && length > 0) env->SetByteArrayRegion(bytes, 0, length, reinterpret_cast<const jbyte *>(text));
    return bytes;
}

extern "C" JNIEXPORT void JNICALL
Java_dev_igol_flusso_Engine_nativeClose(JNIEnv *, jclass, jlong handle) {
    if (handle) transcribe_session_free(reinterpret_cast<transcribe_session *>(handle));
}

// MARK: - Voice activity (Silero VAD, bundled): skip silence before transcribing

struct Vad {
    transcribe_model *model;
    transcribe_vad_session *session;
};

extern "C" JNIEXPORT jlong JNICALL
Java_dev_igol_flusso_Engine_nativeVadOpen(JNIEnv *env, jclass, jstring jpath) {
    init_once();
    const char *path = env->GetStringUTFChars(jpath, nullptr);
    if (!path) return 0;
    transcribe_model *model = nullptr;
    transcribe_status status = transcribe_model_load_file(path, nullptr, &model);
    env->ReleaseStringUTFChars(jpath, path);
    if (status != TRANSCRIBE_OK || !model) {
        LOGE("VAD model failed to load");
        return 0;
    }
    transcribe_vad_session *session = nullptr;
    if (transcribe_vad_session_init(model, nullptr, &session) != TRANSCRIBE_OK || !session) {
        transcribe_model_free(model);
        LOGE("VAD session failed to start");
        return 0;
    }
    auto *vad = new (std::nothrow) Vad{model, session};
    if (!vad) {
        transcribe_vad_session_free(session);
        transcribe_model_free(model);
        return 0;
    }
    return reinterpret_cast<jlong>(vad);
}

extern "C" JNIEXPORT void JNICALL
Java_dev_igol_flusso_Engine_nativeVadClose(JNIEnv *, jclass, jlong handle) {
    auto *vad = reinterpret_cast<Vad *>(handle);
    if (!vad) return;
    transcribe_vad_session_free(vad->session);
    transcribe_model_free(vad->model);
    delete vad;
}

/**
 * The speech in `samples`, with silence at the ends removed and pauses
 * longer than 0.5 s shortened; an empty array when there is clearly no
 * speech; the input itself when the VAD is unsure or fails. Same logic as
 * the Mac app's TranscriptionEngine.speechOnly.
 */
static jfloatArray speech_only(JNIEnv *env, jlong handle, jfloatArray jsamples);

extern "C" JNIEXPORT jfloatArray JNICALL
Java_dev_igol_flusso_Engine_nativeSpeechOnly(JNIEnv *env, jclass, jlong handle, jfloatArray jsamples) {
    // No C++ exception may cross JNI: out of memory means "transcribe as is".
    try {
        return speech_only(env, handle, jsamples);
    } catch (const std::bad_alloc &) {
        return jsamples;
    }
}

static jfloatArray speech_only(JNIEnv *env, jlong handle, jfloatArray jsamples) {
    auto *vad = reinterpret_cast<Vad *>(handle);
    const jsize count = env->GetArrayLength(jsamples);
    if (!vad || count < 512) return jsamples;

    std::vector<float> samples;
    try {
        samples.resize(count);
    } catch (const std::bad_alloc &) {
        return jsamples; // not enough memory to trim: transcribe as is
    }
    env->GetFloatArrayRegion(jsamples, 0, count, samples.data());

    transcribe_vad_params params;
    transcribe_vad_params_init(&params);
    // Lenient settings: losing a short word is worse than keeping some silence.
    params.threshold = 0.4f;
    params.min_speech_ms = 90;
    params.min_silence_ms = 300;
    params.speech_pad_ms = 200;
    if (transcribe_vad_run(vad->session, samples.data(), count, &params) != TRANSCRIBE_OK) return jsamples;
    transcribe_vad_result result;
    transcribe_vad_result_init(&result);
    if (transcribe_vad_get_result(vad->session, &result) != TRANSCRIBE_OK) return jsamples;

    struct Range { int64_t start, end; };
    std::vector<Range> segments;
    for (int i = 0; i < result.n_segments; i++) {
        transcribe_vad_segment segment;
        transcribe_vad_segment_init(&segment);
        transcribe_vad_get_segment(vad->session, i, &segment);
        int64_t start = std::clamp<int64_t>(segment.start_sample, 0, count);
        int64_t end = std::clamp<int64_t>(segment.end_sample, start, count);
        if (end > start) segments.push_back({start, end});
    }
    const float *p = transcribe_vad_probs(vad->session);
    std::vector<float> probs;
    if (p && result.n_probs > 0) probs.assign(p, p + result.n_probs);
    const int64_t nprobs = static_cast<int64_t>(probs.size());

    if (segments.empty()) {
        // Some frames looked a bit like speech: let the model decide.
        float best = 0;
        for (float v : probs) best = std::max(best, v);
        return best >= 0.2f ? jsamples : env->NewFloatArray(0);
    }

    // Quiet speech scores low: grow each segment over the neighbouring
    // frames that still look a little like speech (across dips of up to
    // `bridge` frames between words), then pad it.
    const int64_t frame = 512, pad = 4000, bridge = 10;
    const float weak = 0.1f;
    std::vector<Range> grown;
    for (const Range &s : segments) {
        int64_t first = std::min(s.start / frame, nprobs);
        for (;;) {
            int64_t found = -1;
            for (int64_t j = std::max<int64_t>(0, first - bridge); j < first; j++) {
                if (probs[j] >= weak) { found = j; break; }
            }
            if (found < 0) break;
            first = found;
        }
        int64_t last = std::min((s.end + frame - 1) / frame, nprobs);
        for (;;) {
            int64_t found = -1;
            for (int64_t j = std::min(nprobs, last + bridge) - 1; j >= last; j--) {
                if (probs[j] >= weak) { found = j; break; }
            }
            if (found < 0) break;
            last = found + 1;
        }
        int64_t start = std::max<int64_t>(0, std::min(s.start, first * frame - pad));
        int64_t end = std::min<int64_t>(count, std::max(s.end, last * frame + pad));
        if (!grown.empty() && start <= grown.back().end) {
            grown.back().end = std::max(grown.back().end, end);
        } else {
            grown.push_back({start, end});
        }
    }

    const int64_t maxGap = 8000; // 0.5 s
    std::vector<float> out;
    try {
        out.reserve(count);
    } catch (const std::bad_alloc &) {
        return jsamples;
    }
    for (size_t i = 0; i < grown.size(); i++) {
        if (i > 0) {
            int64_t gapStart = grown[i - 1].end, gapEnd = grown[i].start;
            if (gapEnd - gapStart <= maxGap) {
                out.insert(out.end(), samples.begin() + gapStart, samples.begin() + gapEnd);
            } else {
                // Keep the start and end of the pause, so it still sounds like one.
                out.insert(out.end(), samples.begin() + gapStart, samples.begin() + gapStart + maxGap / 2);
                out.insert(out.end(), samples.begin() + gapEnd - maxGap / 2, samples.begin() + gapEnd);
            }
        }
        out.insert(out.end(), samples.begin() + grown[i].start, samples.begin() + grown[i].end);
    }
    LOGI("Speech: %.2f s of %.2f s", out.size() / 16000.0, count / 16000.0);
    jfloatArray array = env->NewFloatArray(static_cast<jsize>(out.size()));
    if (array) env->SetFloatArrayRegion(array, 0, static_cast<jsize>(out.size()), out.data());
    return array;
}
