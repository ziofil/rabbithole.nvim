//! Galactic Pizza Co. - courier routing engine (Rust)
//!
//! QUEST: start on `Dispatcher` in `main()` and zoom until you find out
//! how far a light-year is in this codebase. (Par: 6 popups.)

use std::collections::HashMap;

/// Distance unit. One light-year is exactly 9.46e15 metres, give or take a pizza.
type LightYears = f64;

#[derive(Debug, Clone, Copy, PartialEq)]
struct Coordinates {
    x: LightYears,
    y: LightYears,
    z: LightYears,
}

/// What can go wrong between the oven and the customer.
#[derive(Debug)]
enum Mishap {
    AsteroidBelt { pizzas_lost: u32 },
    WrongPlanet(String),
    CourierAtePizza,
}

type Route = Vec<Coordinates>;
type Outcome = Result<Route, Mishap>;

trait Courier {
    fn name(&self) -> &str;
    fn plan(&self, to: Coordinates) -> Outcome;
}

struct Dispatcher<C: Courier> {
    couriers: HashMap<String, C>,
}

impl<C: Courier> Dispatcher<C> {
    fn send(&self, who: &str, to: Coordinates) -> Outcome {
        match self.couriers.get(who) {
            Some(courier) => courier.plan(to),
            None => Err(Mishap::WrongPlanet(who.to_string())),
        }
    }
}

struct Sam;

impl Courier for Sam {
    fn name(&self) -> &str {
        "Sam"
    }

    fn plan(&self, to: Coordinates) -> Outcome {
        if to.z > 100.0 {
            Err(Mishap::AsteroidBelt { pizzas_lost: 3 })
        } else {
            Ok(vec![to])
        }
    }
}

fn main() {
    let dispatcher: Dispatcher<Sam> = Dispatcher {
        couriers: HashMap::from([("sam".to_string(), Sam)]),
    };
    let zorp = Coordinates { x: 4.2, y: -1.0, z: 13.37 };
    match dispatcher.send("sam", zorp) {
        Ok(route) => println!("{} hops to Zorp", route.len()),
        Err(mishap) => println!("Delivery failed: {mishap:?}"),
    }
    let _ = Sam.name();
    let _ = Mishap::CourierAtePizza;
}
