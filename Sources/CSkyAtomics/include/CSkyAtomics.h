#ifndef CSKYATOMICS_H
#define CSKYATOMICS_H

#include <stdint.h>

// The audio thread and the game thread hand data over through these. Swift's
// Synchronization module needs macOS 15, and this project supports macOS 14.

static inline uint32_t sky_atomic_load(const uint32_t *place) {
    return __atomic_load_n(place, __ATOMIC_ACQUIRE);
}

static inline void sky_atomic_store(uint32_t *place, uint32_t value) {
    __atomic_store_n(place, value, __ATOMIC_RELEASE);
}

/// Stores `value` and returns what was there before.
static inline uint32_t sky_atomic_exchange(uint32_t *place, uint32_t value) {
    return __atomic_exchange_n(place, value, __ATOMIC_ACQ_REL);
}

#endif
