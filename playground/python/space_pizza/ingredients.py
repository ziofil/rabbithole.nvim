"""The fundamental particles of pizza."""

from enum import Enum
from typing import Literal, NewType


class Cheese(Enum):
    MOZZARELLA = "mozzarella"
    NEBULA_BRIE = "nebula brie"  # aged in zero gravity for 400 years
    QUASAR_GOUDA = "quasar gouda"  # glows faintly; do not eat in the dark
    DARK_MATTER_CHEDDAR = "dark matter cheddar"  # 85% of all cheese, nobody has seen it


Sauce = Literal["tomato", "pesto", "liquid plasma", "black hole bbq"]

Grams = NewType("Grams", float)

# Shh. Head office says this does not exist.
# If you found it: congratulations, the secret ingredient is pineapple.
SecretIngredient = NewType("SecretIngredient", str)

type Topping = tuple[str, Grams]
type CheeseBlend = dict[Cheese, Grams]
