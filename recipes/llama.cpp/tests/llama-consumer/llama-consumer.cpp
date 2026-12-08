// Minimal downstream consumer of libllama through find_package(llama).
// Optionally loads a GGUF model given as first argument and tokenizes a prompt.
#include "llama.h"
#include "ggml-backend.h"

#include <cstdio>
#include <cstring>
#include <vector>

int main(int argc, char ** argv) {
    ggml_backend_load_all();
    llama_backend_init();
    printf("[llama-consumer] system info: %s\n", llama_print_system_info());
    if (ggml_backend_dev_by_type(GGML_BACKEND_DEVICE_TYPE_CPU) == nullptr) {
        fprintf(stderr, "[llama-consumer] FAIL: no CPU device\n");
        return 1;
    }
    if (argc > 1) {
        llama_model_params mparams = llama_model_default_params();
        mparams.n_gpu_layers = 0;
        llama_model * model = llama_model_load_from_file(argv[1], mparams);
        if (!model) {
            fprintf(stderr, "[llama-consumer] FAIL: could not load %s\n", argv[1]);
            return 1;
        }
        const llama_vocab * vocab = llama_model_get_vocab(model);
        const char * prompt = "Once upon a time";
        std::vector<llama_token> tokens(64);
        int n = llama_tokenize(vocab, prompt, (int) strlen(prompt), tokens.data(), (int) tokens.size(), true, true);
        printf("[llama-consumer] '%s' -> %d tokens\n", prompt, n);
        llama_model_free(model);
        if (n <= 0) {
            return 1;
        }
    }
    llama_backend_free();
    printf("[llama-consumer] SUCCESS\n");
    return 0;
}
