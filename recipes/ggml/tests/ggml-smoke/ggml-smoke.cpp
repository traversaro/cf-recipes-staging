// Smoke test for the conda-forge ggml packages.
//
// Usage: ggml-smoke [REQUIRED_BACKEND_REG ...]
//
// - loads all dynamic backends with ggml_backend_load_all() (no explicit path,
//   so this exercises the default discovery logic that downstream users get)
// - fails if no CPU device is registered
// - fails if any backend registry named on the command line (e.g. "BLAS") is
//   not registered
// - prints the features of the selected CPU backend variant (ISA dispatch)
// - runs a small matrix multiplication on the CPU backend and checks the result

#include "ggml.h"
#include "ggml-alloc.h"
#include "ggml-backend.h"

#include <cmath>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <vector>

static int check_matmul(ggml_backend_t backend) {
    const int rows_A = 4, cols_A = 2;
    float matrix_A[rows_A * cols_A] = {2, 8, 5, 1, 4, 2, 8, 6};
    const int rows_B = 3, cols_B = 2;
    float matrix_B[rows_B * cols_B] = {10, 5, 9, 9, 5, 4};
    const float expected[12] = {60, 55, 50, 110, 90, 54, 54, 126, 42, 29, 28, 64};

    std::vector<uint8_t> buf(ggml_tensor_overhead() * GGML_DEFAULT_GRAPH_SIZE + ggml_graph_overhead());
    ggml_init_params params = {buf.size(), buf.data(), true};
    ggml_context * ctx = ggml_init(params);
    ggml_tensor * a = ggml_new_tensor_2d(ctx, GGML_TYPE_F32, cols_A, rows_A);
    ggml_tensor * b = ggml_new_tensor_2d(ctx, GGML_TYPE_F32, cols_B, rows_B);
    ggml_tensor * result = ggml_mul_mat(ctx, a, b);
    ggml_cgraph * gf = ggml_new_graph(ctx);
    ggml_build_forward_expand(gf, result);

    ggml_gallocr_t allocr = ggml_gallocr_new(ggml_backend_get_default_buffer_type(backend));
    if (!ggml_gallocr_alloc_graph(allocr, gf)) {
        fprintf(stderr, "[ggml-smoke] FAIL: graph allocation failed\n");
        return 1;
    }
    ggml_backend_tensor_set(a, matrix_A, 0, ggml_nbytes(a));
    ggml_backend_tensor_set(b, matrix_B, 0, ggml_nbytes(b));
    if (ggml_backend_graph_compute(backend, gf) != GGML_STATUS_SUCCESS) {
        fprintf(stderr, "[ggml-smoke] FAIL: graph compute failed\n");
        return 1;
    }
    std::vector<float> out(ggml_nelements(result));
    ggml_backend_tensor_get(result, out.data(), 0, ggml_nbytes(result));

    int ret = 0;
    for (size_t i = 0; i < out.size(); i++) {
        if (std::fabs(out[i] - expected[i]) > 1e-4f) {
            fprintf(stderr, "[ggml-smoke] FAIL: result[%zu] = %f, expected %f\n", i, out[i], expected[i]);
            ret = 1;
        }
    }
    ggml_gallocr_free(allocr);
    ggml_free(ctx);
    if (ret == 0) {
        printf("[ggml-smoke] matmul on %s OK\n", ggml_backend_name(backend));
    }
    return ret;
}

int main(int argc, char ** argv) {
    printf("[ggml-smoke] ggml version %s (commit %s)\n", ggml_version(), ggml_commit());
    const char * conda_prefix = getenv("CONDA_PREFIX");
    printf("[ggml-smoke] CONDA_PREFIX=%s\n", conda_prefix ? conda_prefix : "(unset)");

    ggml_backend_load_all();

    printf("[ggml-smoke] %zu backend registries:\n", ggml_backend_reg_count());
    for (size_t i = 0; i < ggml_backend_reg_count(); i++) {
        ggml_backend_reg_t reg = ggml_backend_reg_get(i);
        printf("  - %s (%zu devices)\n", ggml_backend_reg_name(reg), ggml_backend_reg_dev_count(reg));
    }
    printf("[ggml-smoke] %zu devices:\n", ggml_backend_dev_count());
    for (size_t i = 0; i < ggml_backend_dev_count(); i++) {
        ggml_backend_dev_t dev = ggml_backend_dev_get(i);
        printf("  - %s: %s\n", ggml_backend_dev_name(dev), ggml_backend_dev_description(dev));
    }

    int ret = 0;
    ggml_backend_dev_t cpu_dev = ggml_backend_dev_by_type(GGML_BACKEND_DEVICE_TYPE_CPU);
    if (ggml_backend_dev_count() == 0 || cpu_dev == nullptr) {
        fprintf(stderr, "[ggml-smoke] FAIL: no CPU device registered, dynamic backend discovery is broken\n");
        return 1;
    }

    ggml_backend_reg_t cpu_reg = ggml_backend_dev_backend_reg(cpu_dev);
    auto get_features = (ggml_backend_get_features_t) ggml_backend_reg_get_proc_address(cpu_reg, "ggml_backend_get_features");
    if (get_features) {
        printf("[ggml-smoke] CPU backend features:");
        for (ggml_backend_feature * f = get_features(cpu_reg); f->name; f++) {
            printf(" %s=%s", f->name, f->value);
        }
        printf("\n");
    }

    for (int i = 1; i < argc; i++) {
        if (ggml_backend_reg_by_name(argv[i]) == nullptr) {
            fprintf(stderr, "[ggml-smoke] FAIL: required backend registry '%s' was not loaded\n", argv[i]);
            ret = 1;
        } else {
            printf("[ggml-smoke] required backend registry '%s' loaded\n", argv[i]);
        }
    }

    ggml_backend_t cpu = ggml_backend_dev_init(cpu_dev, nullptr);
    if (cpu == nullptr) {
        fprintf(stderr, "[ggml-smoke] FAIL: could not initialize CPU backend\n");
        return 1;
    }
    ret |= check_matmul(cpu);
    ggml_backend_free(cpu);

    printf("[ggml-smoke] %s\n", ret == 0 ? "SUCCESS" : "FAILURE");
    return ret;
}
