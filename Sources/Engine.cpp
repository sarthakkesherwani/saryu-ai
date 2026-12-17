#include "Engine.h"
#include "llama.h"
#include <algorithm>
#include <atomic>
#include <cstring>
#include <vector>
static llama_model *model;
static llama_context *ctx;
static const llama_vocab *vocab;
static std::atomic_bool stopped(false);
static char prompt[7168];
extern "C" int start_model(const char *path) {
    llama_backend_init();
    auto mp = llama_model_default_params();
    mp.n_gpu_layers = 99;
    model = llama_model_load_from_file(path, mp);
    if (!model)
        return 1;
    if (llama_model_meta_val_str(model, "saryu.system_prompt", prompt, sizeof(prompt)) <= 0)
        return 2;
    vocab = llama_model_get_vocab(model);
    auto cp = llama_context_default_params();
    cp.n_ctx = 7168;
    cp.n_batch = 256;
    cp.n_ubatch = 256;
    cp.n_threads = 4;
    cp.n_threads_batch = 4;
    ctx = llama_init_from_model(model, cp);
    return ctx ? 0 : 3;
}
extern "C" const char *system_prompt() { return prompt; }
extern "C" int token_count(const char *s) {
    return -llama_tokenize(vocab, s, strlen(s), nullptr, 0, false, true);
}
extern "C" void stop_reply() { stopped = true; }
extern "C" void reset_stop() { stopped = false; }
extern "C" int answer(const char *input, void (*emit)(const char *, int)) {
    int n = token_count(input);
    if (n < 1 || n > 4096)
        return -1;
    std::vector<llama_token> tokens(n);
    if (llama_tokenize(vocab, input, strlen(input), tokens.data(), n, false, true) != n)
        return -1;
    llama_memory_clear(llama_get_memory(ctx), true);
    auto s = llama_sampler_chain_init(llama_sampler_chain_default_params());
    llama_sampler_chain_add(
        s, llama_sampler_init_penalties(llama_vocab_n_tokens(vocab), 128, 1.06, 0.0, 0.0));
    llama_sampler_chain_add(s, llama_sampler_init_top_k(20));
    llama_sampler_chain_add(s, llama_sampler_init_top_p(0.83f, 1));
    llama_sampler_chain_add(s, llama_sampler_init_temp(0.42f));
    llama_sampler_chain_add(s, llama_sampler_init_dist(LLAMA_DEFAULT_SEED));
    auto batch = llama_batch_ext_init(ctx);
    int pos = 0, result = 0;
    while (!stopped && pos < 7168) {
        llama_batch_ext_clear(batch);
        int size = std::min(256, int(tokens.size()) - pos);
        for (int j = 0; j < size; ++j) {
            llama_pos p = pos + j;
            int idx = llama_batch_ext_add_token(batch, 0, tokens[p]);
            llama_batch_ext_set_pos(batch, idx, &p);
        }
        llama_batch_ext_set_output_logits(batch, size - 1, true);
        if (llama_process(ctx, LLAMA_PROCESS_TYPE_DECODE, batch)) {
            result = -2;
            break;
        }
        pos += size;
        if (pos < (int)tokens.size())
            continue;
        auto t = llama_sampler_sample(s, ctx, -1);
        if (llama_vocab_is_eog(vocab, t))
            break;
        char buf[1024];
        int len = llama_token_to_piece(vocab, t, buf, sizeof(buf), 0, false);
        if (len < 0) {
            result = -2;
            break;
        }
        emit(buf, len);
        tokens.push_back(t);
        if (int(tokens.size()) - n >= 3072) {
            result = 2;
            break;
        }
    }
    llama_batch_ext_free(batch);
    llama_sampler_free(s);
    return stopped ? 1 : result;
}
extern "C" void release_model(void) {
    if (ctx) {
        llama_free(ctx);
        ctx = nullptr;
    }
    if (model) {
        llama_model_free(model);
        model = nullptr;
    }
    llama_backend_free();
}
