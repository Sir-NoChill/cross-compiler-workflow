/* hello_march.c -- Forces emission of the characteristic instruction for
 * each x86-64 microarchitecture level using inline assembly so the
 * optimizer cannot elide the instruction.
 *
 * The #ifdef guards are set by clang from the -march= flag:
 *   x86-64-v4 -> __AVX512F__
 *   x86-64-v3 -> __AVX2__
 *   x86-64-v2 -> __SSE4_2__
 *   x86-64    -> none of the above
 *
 * The inline asm clobbers ensure the instruction actually appears in the
 * object file regardless of optimisation level.
 */
#include <stdint.h>

/* noinline so the call cannot be inlined away by the caller */
static __attribute__((noinline)) int use_feature(uint32_t x)
{
#if defined(__AVX512F__)
    /* v4: EVEX-encoded 512-bit operation -- zmm register mandatory */
    __asm__ volatile (
        "vpxord %%zmm0, %%zmm0, %%zmm0"
        ::: "zmm0"
    );
    return (int)x;

#elif defined(__AVX2__)
    /* v3: VEX-encoded 256-bit operation -- ymm register mandatory */
    __asm__ volatile (
        "vpxor %%ymm0, %%ymm0, %%ymm0"
        ::: "ymm0"
    );
    return (int)x;

#elif defined(__SSE4_2__)
    /* v2: POPCNT -- the canonical SSE4.2 / x86-64-v2 instruction */
    uint32_t result;
    __asm__ volatile (
        "popcnt %1, %0"
        : "=r"(result)
        : "r"(x)
    );
    return (int)result;

#else
    /* v1 baseline: no level-specific instructions */
    return (int)x;
#endif
}

/* argc is unknown at compile time so the compiler cannot propagate a
 * constant into use_feature() and eliminate the body. */
int main(int argc, char *argv[])
{
    (void)argv;
    return use_feature((uint32_t)argc) > 0 ? 0 : 1;
}
