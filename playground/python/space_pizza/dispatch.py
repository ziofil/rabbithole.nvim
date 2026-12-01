"""Mission control. Where orders go in and (usually) pizzas come out."""

import math
from dataclasses import dataclass

from .cosmos import Galaxy, Planet
from .couriers import Courier, Excuse
from .menu import Pizza, Slice

type Route = list[Planet]
type Order = tuple[Planet, list[Pizza]]
type HalfEatenOrder = tuple[Planet, list[Slice]]  # the courier got hungry
type OrderOrDisaster = Order | HalfEatenOrder | Excuse


@dataclass
class Dispatch:
    galaxy: Galaxy
    fleet: list[Courier]
    queue: list[OrderOrDisaster]

    def plan_route(self) -> Route:
        """Closest planets first. Hot pizza waits for no one."""
        planets = [p for system in self.galaxy.values() for p in system.planets]
        return sorted(planets, key=lambda p: math.dist((0, 0, 0), p.position))
