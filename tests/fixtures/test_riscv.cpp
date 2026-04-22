// test_riscv.cpp -- RISC-V-specific verification program
//
// Exercises:
//   - ABI detection via __riscv_* preprocessor macros (compile-time)
//   - Floating-point computation (runtime-verifies lp64d vs lp64/ilp32)
//   - XLEN detection (32-bit vs 64-bit)
//   - Heavy C++ stdlib usage (exceptions, vectors, algorithms, polymorphism)
//
// Expected stdout (substrings the test checks for):
//   xlen=64      (or 32)
//   float=double (or soft)
//   fp-test: ok
//   stl-test: sum=55
//   exception-test: caught
//   ok

#include <iostream>
#include <memory>
#include <numeric>
#include <stdexcept>
#include <vector>

// -- Compile-time ABI introspection --------------------------------------------

static constexpr const char* xlen_str() {
#if __riscv_xlen == 64
    return "64";
#elif __riscv_xlen == 32
    return "32";
#else
    return "unknown";
#endif
}

static constexpr const char* float_abi_str() {
#if defined(__riscv_float_abi_double)
    return "double";
#elif defined(__riscv_float_abi_single)
    return "single";
#elif defined(__riscv_float_abi_soft)
    return "soft";
#else
    return "unknown";
#endif
}

static constexpr bool has_vector() {
#if defined(__riscv_v) || defined(__riscv_vector)
    return true;
#else
    return false;
#endif
}

static constexpr bool has_compressed() {
#if defined(__riscv_c) || defined(__riscv_compressed)
    return true;
#else
    return false;
#endif
}

// -- Runtime FP test -- works for both hard and soft float ABIs ----------------

// Use volatile inputs so the optimiser cannot constant-fold.
static double fp_compute(volatile double x, volatile double y) {
    double acc = 0.0;
    for (int i = 0; i < 32; i++) {
        double t = x * y + static_cast<double>(i);
        acc += t * t;
    }
    return acc;
}

// -- Exception hierarchy (exercises __cxa_throw + unwinder) --------------------

struct RiscvError : std::runtime_error {
    int code;
    RiscvError(const std::string& m, int c) : std::runtime_error(m), code(c) {}
};

struct Shape {
    virtual int id() const = 0;
    virtual ~Shape() = default;
};
struct A : Shape { int id() const override { return 1; } };
struct B : Shape { int id() const override { return 2; } };

int main()
{
    std::cout << "xlen=" << xlen_str() << "\n";
    std::cout << "float=" << float_abi_str() << "\n";
    std::cout << "compressed=" << (has_compressed() ? "yes" : "no") << "\n";
    std::cout << "vector=" << (has_vector() ? "yes" : "no") << "\n";

    // FP smoke test -- should produce the same result with hard/soft float.
    // Expected: sum of (x*y + i)^2 for i in 0..31 = 14586 when x=1.5,y=2.5.
    double r = fp_compute(1.5, 2.5);
    if (r > 14585.0 && r < 14587.0) {
        std::cout << "fp-test: ok\n";
    } else {
        std::cout << "fp-test: FAIL r=" << r << "\n";
        return 1;
    }

    // STL / numeric algorithms
    std::vector<int> v(10);
    std::iota(v.begin(), v.end(), 1);
    int sum = std::accumulate(v.begin(), v.end(), 0);
    std::cout << "stl-test: sum=" << sum << "\n";
    if (sum != 55) return 2;

    // Polymorphism via unique_ptr
    std::vector<std::unique_ptr<Shape>> shapes;
    shapes.push_back(std::make_unique<A>());
    shapes.push_back(std::make_unique<B>());
    int id_sum = 0;
    for (const auto& s : shapes) id_sum += s->id();
    if (id_sum != 3) return 3;

    // Exception handling (tests unwinder: __gcc_personality_v0, _Unwind_*)
    try {
        throw RiscvError("test", 42);
    } catch (const RiscvError& e) {
        if (e.code == 42) {
            std::cout << "exception-test: caught\n";
        } else {
            std::cout << "exception-test: wrong code\n";
            return 4;
        }
    }

    std::cout << "ok\n";
    return 0;
}
