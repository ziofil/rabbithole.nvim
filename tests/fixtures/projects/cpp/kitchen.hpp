// Galactic Pizza Co. - kitchen robot controller (C++)
//
// QUEST: in kitchen.cpp, start on `Kitchen` and zoom until you find out
// what a topping is measured in. (Par: 5 popups.)
#pragma once

#include <array>
#include <cstdint>
#include <string>
#include <vector>

namespace gpc {

using Grams = std::uint32_t;

/// One topping on one pizza. Pineapple is stored separately, under guard.
struct Topping {
    std::string name;
    Grams amount;
};

template <typename T, std::size_t N>
using Tray = std::array<T, N>;

using ToppingTray = Tray<Topping, 12>;

enum class Arm { Left, Right, Spare /* do not ask about the spare arm */ };

template <typename Item>
class Station {
public:
    explicit Station(Arm arm) : arm_(arm) {}
    void load(const Item& item) { items_.push_back(item); }

private:
    Arm arm_;
    std::vector<Item> items_;
};

class Kitchen {
public:
    Station<ToppingTray> toppings{Arm::Left};
    Station<std::string> dough{Arm::Right};
};

}  // namespace gpc
