#include <iostream>

#include "kitchen.hpp"

int main() {
    gpc::Kitchen kitchen;
    gpc::ToppingTray tray{};
    tray[0] = gpc::Topping{"meteor mushrooms", 80};
    kitchen.toppings.load(tray);
    kitchen.dough.load("wormhole crust");
    std::cout << "Kitchen ready. First topping: " << tray[0].name << "\n";
    return 0;
}
