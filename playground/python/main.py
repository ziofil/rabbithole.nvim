"""
GALACTIC PIZZA CO. - DISPATCH TERMINAL

Welcome, new hire! Before your first shift you must learn the type system.
Put the cursor on a type and press <leader>k. Inside a popup, move onto
another type and press <leader>k again. q closes a popup, Q closes them all.

QUESTS (answers in README.md, in rot13 so you can't peek by accident)

  1. Warm-up:    Which cheeses can a Crust be stuffed with?
  2. Navigator:  What is a Galaxy made of, all the way down to plain floats?
  3. Disaster:   An OrderOrDisaster can be three things. What arguments
                 does the disaster take?
  4. Paycheck:   What is a Tip, *really*?
  5. Spy:        Find the secret ingredient. Head office says it doesn't exist.
  6. Deep dive:  Starting from `Dispatch` below, open popups until you reach
                 `Grams`. How many popups deep is your stack?
                 (Par is 7. The route goes through a half-eaten order.)
  7. Bonus:      What is the slowest vehicle in the fleet?
"""

from dataclasses import dataclass

from space_pizza.cosmos import Atmosphere, Coordinates, Galaxy, Planet, Star, StarSystem
from space_pizza.couriers import Courier, DeliveryReceipt, Excuse, Vehicle
from space_pizza.dispatch import Dispatch, OrderOrDisaster
from space_pizza.ingredients import Cheese, Grams, SecretIngredient
from space_pizza.menu import Crust, Menu, Pizza

ZORP = Planet(
    name="Zorp",
    position=Coordinates(4.2, -1.0, 13.37),
    atmosphere=Atmosphere(breathable=False, smells_like="burnt toast"),
    gravity_g=0.3,
)
GLORB = Planet(
    name="Glorb",
    position=Coordinates(0.5, 0.5, 0.5),
    atmosphere={"breathable": True, "smells_like": "fresh basil"},
    gravity_g=2.5,
)
KEPLER_PIE = Planet(
    name="Kepler-3.14",
    position=Coordinates(3.14, 1.59, 2.65),
    atmosphere={"breathable": True, "smells_like": "oregano, faintly"},
    gravity_g=1.0,
)

GALAXY: Galaxy = {
    "Sector 7": StarSystem(
        star=Star("Big Mozz", spectral_class="G", surface_temp_k=5772),
        planets=[ZORP, GLORB],
    ),
    "The Crust Belt": StarSystem(
        star=Star("Calzonia Prime", spectral_class="M", surface_temp_k=3100),
        planets=[KEPLER_PIE],
    ),
}

MENU: Menu = {
    "Big Bang": Pizza(
        name="Big Bang",
        crust=Crust("deep dish", stuffed_with=Cheese.QUASAR_GOUDA),
        sauce="liquid plasma",
        cheese={Cheese.MOZZARELLA: Grams(200)},
        toppings=[("meteor mushrooms", Grams(80)), ("asteroid anchovies", Grams(12))],
    ),
    "Event Horizon": Pizza(
        name="Event Horizon",
        crust=Crust("wormhole"),
        sauce="black hole bbq",
        cheese={Cheese.NEBULA_BRIE: Grams(150), Cheese.DARK_MATTER_CHEDDAR: Grams(0)},
        secret=SecretIngredient("pineapple"),
    ),
}


@dataclass
class SpaceScooterSam:
    name: str = "Sam"
    vehicle: Vehicle = Vehicle.SPACE_SCOOTER

    def deliver(self, pizza: Pizza, to: Planet) -> DeliveryReceipt:
        hazard_pay = not to.atmosphere["breathable"]
        tip = 50.0 if hazard_pay else 5.0
        return (self, to, tip)


def blame_the_asteroids(courier: Courier, pizza: Pizza) -> str:
    return f"{courier.name} hit an asteroid belt. The {pizza.name} did not survive."


def main() -> None:
    sam = SpaceScooterSam()
    excuse: Excuse = blame_the_asteroids
    queue: list[OrderOrDisaster] = [
        (ZORP, [MENU["Big Bang"]]),
        (GLORB, [(MENU["Event Horizon"], 0.5)]),  # Sam got hungry
        excuse,
    ]
    dispatch = Dispatch(galaxy=GALAXY, fleet=[sam], queue=queue)

    print("Route:", " -> ".join(p.name for p in dispatch.plan_route()))
    for item in dispatch.queue:
        if callable(item):
            print("DISASTER:", item(sam, MENU["Big Bang"]))
            continue
        planet, stuff = item
        for thing in stuff:
            pizza, eaten = (thing, 1.0) if isinstance(thing, Pizza) else thing
            courier, where, tip = sam.deliver(pizza, planet)
            print(f"{courier.name} delivered {eaten:.0%} of the {pizza.name} to {where.name}. Tip: {tip}")


if __name__ == "__main__":
    main()
