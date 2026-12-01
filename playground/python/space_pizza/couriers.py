"""The brave souls who carry hot pizza through cold space."""

from __future__ import annotations

from collections.abc import Callable
from enum import Enum, auto
from typing import Protocol

from .cosmos import Planet
from .menu import Pizza


class Vehicle(Enum):
    SPACE_SCOOTER = auto()
    COMET_SURFBOARD = auto()
    VERY_LONG_LADDER = auto()  # slow, but surprisingly reliable


class Courier(Protocol):
    name: str
    vehicle: Vehicle

    def deliver(self, pizza: Pizza, to: Planet) -> DeliveryReceipt: ...


type Tip = float
type DeliveryReceipt = tuple[Courier, Planet, Tip]

# Every courier keeps one of these ready.
type Excuse = Callable[[Courier, Pizza], str]
