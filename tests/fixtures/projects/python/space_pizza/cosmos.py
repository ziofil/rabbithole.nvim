"""Where the customers live."""

from typing import Literal, NamedTuple, TypedDict


class Coordinates(NamedTuple):
    x: float
    y: float
    z: float  # yes, space has a z axis. That's what makes it hard.


class Atmosphere(TypedDict):
    breathable: bool
    smells_like: str


class Planet(NamedTuple):
    name: str
    position: Coordinates
    atmosphere: Atmosphere
    gravity_g: float  # above 3.0 the deep dish becomes a thin crust


SpectralClass = Literal["O", "B", "A", "F", "G", "K", "M"]  # Oh Be A Fine Pizza, Kindly Margherita


class Star(NamedTuple):
    name: str
    spectral_class: SpectralClass
    surface_temp_k: float  # head office uses these as pizza ovens


class StarSystem(NamedTuple):
    star: Star
    planets: list[Planet]


type Galaxy = dict[str, StarSystem]
