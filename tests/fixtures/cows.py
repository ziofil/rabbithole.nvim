"""Fixture for tests/smoke.lua."""

from dataclasses import dataclass
from typing import Literal, Tuple, Union

Breed = Literal["holstein", "jersey", "angus"]


@dataclass
class Cow:
    name: str
    breed: Breed
    weight_kg: float


CowPair = Tuple[Cow, Cow]

Herd = Union[
    list[CowPair],
    dict[str, Cow],
]

type Barn = dict[str, Herd]


def count_cows(barn: Barn) -> int:
    total = 0
    for herd in barn.values():
        total += len(herd)
    return total
