"""What's on the menu. Prices in Galactic Credits, not refundable after re-entry."""

from dataclasses import dataclass, field
from typing import Literal

from .ingredients import Cheese, CheeseBlend, Sauce, SecretIngredient, Topping

CrustStyle = Literal[
    "thin",
    "deep dish",
    "wormhole",  # infinitely thin AND infinitely deep
]


@dataclass(frozen=True)
class Crust:
    style: CrustStyle
    stuffed_with: Cheese | None = None


@dataclass
class Pizza:
    name: str
    crust: Crust
    sauce: Sauce
    cheese: CheeseBlend
    toppings: list[Topping] = field(default_factory=list)
    secret: SecretIngredient | None = None


type Fraction = float  # 1.0 = whole pizza, 0.0 = courier was hungry
type Slice = tuple[Pizza, Fraction]
type Menu = dict[str, Pizza]
