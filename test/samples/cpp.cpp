#include <vector>

namespace demo {
template <typename T>
class Box {
public:
    explicit Box(T v) : value(v) {}
    T get() const { return value; }
private:
    T value;
};
}

int main() {
    std::vector<int> v{1, 2, 3};
    demo::Box<int> b(v.size());
    return b.get() > 0 ? 0 : 1;
}
