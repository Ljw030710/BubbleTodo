#include "Q8Bridge.h"
#include <TargetConditionals.h>
#include <llama.h>
#include <mtmd.h>
#include <mtmd-helper.h>
#include <algorithm>
#include <atomic>
#include <cmath>
#include <cstring>
#include <memory>
#include <mutex>
#include <string>
#include <vector>

struct BTQ8Job { std::atomic<bool> cancelled{false}; };
BTQ8Job *btq8_create() { return new(std::nothrow) BTQ8Job; }
void btq8_cancel(BTQ8Job *j) { if (j) j->cancelled.store(true); }
void btq8_destroy(BTQ8Job *j) { delete j; }

namespace {
constexpr int maxOutput = 192;
constexpr llama_token separator = 35607;
constexpr float continuationBias = -1.7535f;
std::once_flag backend;
bool shouldAbort(void *user) { return static_cast<BTQ8Job *>(user)->cancelled.load(); }
template<auto Free, typename T>
auto owned(T *value) { return std::unique_ptr<T, decltype(Free)>(value, Free); }

int evaluate(BTQ8Job *job, const char *modelPath, const char *visionPath,
             const char *prompt, const uint8_t *pixels, int width, int height,
             char *out, size_t capacity) {
    if (job->cancelled) return 1;
    std::call_once(backend, [] { llama_backend_init(); });
    auto mp = llama_model_default_params();
    mp.n_gpu_layers = TARGET_OS_SIMULATOR ? 0 : 99;
    mp.progress_callback_user_data = job;
    mp.progress_callback = [](float, void *p) { return !shouldAbort(p); };
    auto model = owned<llama_model_free>(llama_model_load_from_file(modelPath, mp));
    if (!model) return 2;
    auto vocab = llama_model_get_vocab(model.get());
    const auto count = llama_vocab_n_tokens(vocab);
    if (count <= separator) return 2;
    auto cp = llama_context_default_params();
    cp.n_ctx = 4096;
    cp.n_batch = 2048;
    cp.n_ubatch = 512;
    cp.n_threads = 4;
    cp.n_threads_batch = 4;
    cp.abort_callback = shouldAbort;
    cp.abort_callback_data = job;
    auto ctx = owned<llama_free>(llama_init_from_model(model.get(), cp));
    if (!ctx) return 3;
    llama_pos pos = 0;
    {
        auto vp = mtmd_context_params_default();
        vp.use_gpu = !TARGET_OS_SIMULATOR;
        vp.n_threads = 4;
        vp.warmup = false;
        vp.print_timings = false;
        auto vision = owned<mtmd_free>(mtmd_init_from_file(visionPath, model.get(), vp));
        if (!vision || !mtmd_support_vision(vision.get())) return 2;
        if (job->cancelled) return 1;
        if (!pixels) return 0; // Install-time check, never generate a response.
        std::vector<uint8_t> rgb(size_t(width)*height*3);
        for (size_t i=0; i<rgb.size()/3; ++i) std::memcpy(&rgb[3*i], pixels+4*i, 3);
        auto bitmap = owned<mtmd_bitmap_free>(mtmd_bitmap_init(width, height, rgb.data()));
        if (!bitmap) return 4;
        // MiniCPM-V template with thinking disabled, as in the v4 Q8 validation run.
        const std::string start = "<|im_start|>user\n";
        const std::string end = std::string("\n") + prompt +
            "<|im_end|>\n<|im_start|>assistant\n<think>\n\n</think>\n\n";
        mtmd_input_text a{start.data(),start.size(),false,true}, b{end.data(),end.size(),false,true};
        mtmd_input_part first{&a,nullptr}, photo{nullptr,bitmap.get()}, last{&b,nullptr};
        const mtmd_input_part *parts[] = {&first,&photo,&last};
        auto chunks = owned<mtmd_input_chunks_free>(mtmd_input_chunks_init());
        if (!chunks || mtmd_tokenize_from_parts(vision.get(),chunks.get(),parts,3,true)) return 4;
        if (mtmd_helper_get_n_tokens(chunks.get()) + maxOutput > llama_n_ctx(ctx.get())) return 5;
        if (job->cancelled) return 1;
        if (mtmd_helper_eval_chunks(vision.get(),ctx.get(),chunks.get(),0,0,
                llama_n_batch(ctx.get()),true,&pos)) return 6;
    }
    // Explicit positions preserve the image's M-RoPE offset.
    std::string text;
    for (int i=0;i<maxOutput;i++) {
        if (job->cancelled) return 1;
        auto scores = llama_get_logits_ith(ctx.get(),-1);
        if (!scores) return 6;
        scores[separator] += continuationBias;
        auto best = std::max_element(scores,scores+count);
        if (!std::isfinite(*best)) return 6;
        llama_token id = static_cast<llama_token>(best - scores);
        if (llama_vocab_is_eog(vocab,id)) {
            if (text.empty() || text.size() >= capacity) return 6;
            std::memcpy(out,text.c_str(),text.size()+1);
            return 0;
        }
        char buff[1024];
        auto n = llama_token_to_piece(vocab,id,buff,sizeof(buff),0,false);
        if (n < 0 || text.size()+n >= capacity) return 5;
        text.append(buff,n);
        int32_t nseq = 1;
        llama_seq_id seq = 0, *seqs = &seq;
        int8_t logits = 1;
        llama_batch batch{1,&id,nullptr,&pos,&nseq,&seqs,&logits};
        if (llama_decode(ctx.get(),batch)) return 6;
        ++pos;
    }
    return 5;
}
}

int btq8_run(BTQ8Job *job, const char *modelPath, const char *visionPath,
             const char *prompt, const uint8_t *pixels, size_t byteCount,
             int width, int height, char *json, size_t capacity) {
    if (!job || !modelPath || !visionPath || !prompt || !pixels || !json ||
        width <= 0 || height <= 0 || width > 4096 || height > 4096 ||
        byteCount != size_t(width)*height*4 || !capacity) return 4;
    try {
        const int status = evaluate(job,modelPath,visionPath,prompt,pixels,width,height,json,capacity);
        return job->cancelled ? 1 : status;
    } catch (...) { return 6; }
}

int btq8_probe(const char *modelPath, const char *visionPath) {
    if (!modelPath || !visionPath) return 2;
    BTQ8Job job;
    try {
        return evaluate(&job, modelPath, visionPath, nullptr, nullptr, 0, 0, nullptr, 0);
    } catch (...) { return 3; }
}
