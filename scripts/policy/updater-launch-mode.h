#ifndef MAVERICKS_UPDATER_LAUNCH_MODE_H
#define MAVERICKS_UPDATER_LAUNCH_MODE_H

#include <string.h>

/* An explicit request for interaction wins over a scheduled-launch flag. */
typedef enum {
    MAV_UPDATER_SILENT = 0,
    MAV_UPDATER_BACKGROUND,
    MAV_UPDATER_USER
} mav_updater_launch_mode_t;

static inline mav_updater_launch_mode_t
mav_updater_launch_mode(int argc, const char **argv) {
    mav_updater_launch_mode_t mode = MAV_UPDATER_SILENT;
    for (int i = 1; i < argc; i++) {
        if (strcmp(argv[i], "--user") == 0) return MAV_UPDATER_USER;
        if (strcmp(argv[i], "--background") == 0) mode = MAV_UPDATER_BACKGROUND;
    }
    return mode;
}

static inline int
mav_updater_should_check(mav_updater_launch_mode_t mode, int automatic_checks) {
    return mode != MAV_UPDATER_BACKGROUND || automatic_checks;
}
#endif
