// test_cxx.cpp -- Non-trivial C++ program exercising the major parts of
// libstdc++ that a cross-compiled binary depends on:
//   - Heap allocation (unique_ptr, vector, string)
//   - Virtual dispatch (vtable, RTTI)
//   - Exception handling (__cxa_throw, _Unwind_RaiseException)
//   - STL algorithms and containers
//   - std::ostream / std::cout
//
// Expected stdout (order matters for the QEMU test assertions):
//   sum=55
//   Circle r=3 area=28.2743
//   Rectangle 4x5 area=20
//   caught AppError code=42: intentional error
//   CROSS COMPILATION WORKS
//   vec: 1 2 3 4 5
//   nested exception: inner
//   ok

#include <algorithm>
#include <iostream>
#include <memory>
#include <numeric>
#include <sstream>
#include <stdexcept>
#include <string>
#include <vector>

// -- Virtual dispatch ---------------------------------------------------------

struct Shape {
    virtual double area() const = 0;
    virtual std::string describe() const = 0;
    virtual ~Shape() = default;
};

struct Circle : Shape {
    double r;
    explicit Circle(double radius) : r(radius) {}
    double area() const override { return 3.14159265358979323846 * r * r; }
    std::string describe() const override {
        std::ostringstream o;
        o << "Circle r=" << r << " area=" << area();
        return o.str();
    }
};

struct Rectangle : Shape {
    double w, h;
    Rectangle(double width, double height) : w(width), h(height) {}
    double area() const override { return w * h; }
    std::string describe() const override {
        std::ostringstream o;
        o << "Rectangle " << w << "x" << h << " area=" << area();
        return o.str();
    }
};

// -- Exception hierarchy -------------------------------------------------------

struct AppError : std::runtime_error {
    int code;
    AppError(const std::string& msg, int c)
        : std::runtime_error(msg), code(c) {}
};

int main()
{
    // 1. STL algorithms
    std::vector<int> nums(10);
    std::iota(nums.begin(), nums.end(), 1);
    int sum = std::accumulate(nums.begin(), nums.end(), 0);
    std::cout << "sum=" << sum << "\n";

    // 2. Polymorphism via unique_ptr
    std::vector<std::unique_ptr<Shape>> shapes;
    shapes.push_back(std::make_unique<Circle>(3.0));
    shapes.push_back(std::make_unique<Rectangle>(4.0, 5.0));
    for (const auto& s : shapes) {
        std::cout << s->describe() << "\n";
    }

    // 3. Custom exception (exercises __cxa_throw + _Unwind_RaiseException)
    try {
        throw AppError("intentional error", 42);
    } catch (const AppError& e) {
        std::cout << "caught AppError code=" << e.code
                  << ": " << e.what() << "\n";
    } catch (const std::exception&) {
        std::cout << "FAIL: wrong catch branch\n";
        return 1;
    }

    // 4. std::string transform
    std::string s = "cross compilation works";
    std::transform(s.begin(), s.end(), s.begin(),
        [](unsigned char c) { return static_cast<char>(std::toupper(c)); });
    std::cout << s << "\n";

    // 5. Sort + range-for over ints
    std::vector<int> v = {3, 1, 4, 1, 5};
    std::sort(v.begin(), v.end());
    v.erase(std::unique(v.begin(), v.end()), v.end());
    std::cout << "vec:";
    for (int x : v) std::cout << " " << x;
    std::cout << "\n";

    // 6. Nested exception re-throw
    try {
        try {
            throw std::runtime_error("inner");
        } catch (...) {
            std::throw_with_nested(std::runtime_error("outer"));
        }
    } catch (const std::runtime_error& e) {
        try {
            std::rethrow_if_nested(e);
        } catch (const std::runtime_error& inner) {
            std::cout << "nested exception: " << inner.what() << "\n";
        }
    }

    std::cout << "ok\n";
    return 0;
}
