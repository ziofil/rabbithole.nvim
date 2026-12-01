#include <stdio.h>

#include "oven.h"

static void panic(Oven *oven, OvenState previous) {
    (void)previous;
    printf("%s is on fire! Switching to backup oven.\n", oven->name);
}

bool oven_start(Oven *oven, const Recipe *recipe, AlarmHandler on_alarm) {
    oven->recipe = recipe;
    oven->state = OVEN_PREHEATING;
    if ((*recipe)[0].target > 900) {
        on_alarm(oven, oven->state);
        oven->state = OVEN_ON_FIRE;
        return false;
    }
    oven->state = OVEN_BAKING;
    return true;
}

int main(void) {
    static const Recipe margherita = {
        {.target = 750, .duration = 90000},
        {.target = 500, .duration = 30000},
    };
    Oven oven = {.name = "Big Mozz Mk II", .state = OVEN_IDLE, .current_temp = 293};
    oven_start(&oven, &margherita, panic);
    printf("%s state: %d\n", oven.name, oven.state);
    return 0;
}
