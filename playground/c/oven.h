/* Galactic Pizza Co. - oven control firmware v3.14
 *
 * QUEST: in oven.c, start on `Recipe` in oven_start() and zoom until you
 * reach the integer type a target temperature is really stored in.
 * (Par: 5 popups.)
 */
#ifndef OVEN_H
#define OVEN_H

#include <stdbool.h>
#include <stdint.h>

/* Stars are hot. Our ovens are hotter. */
typedef uint16_t Kelvin;
typedef Kelvin Setpoint;
typedef uint32_t Millis;

typedef enum {
    OVEN_IDLE,
    OVEN_PREHEATING,
    OVEN_BAKING,
    OVEN_ON_FIRE, /* not a bug: "extra crispy" mode */
} OvenState;

typedef struct {
    Setpoint target;
    Millis duration;
} BakeStep;

/* Max 8 steps. Nobody needs 9. */
typedef BakeStep Recipe[8];

typedef struct Oven {
    const char *name;
    OvenState state;
    Kelvin current_temp;
    const Recipe *recipe;
    struct Oven *backup; /* in case this one catches fire */
} Oven;

typedef void (*AlarmHandler)(Oven *oven, OvenState previous);

bool oven_start(Oven *oven, const Recipe *recipe, AlarmHandler on_alarm);

#endif /* OVEN_H */
