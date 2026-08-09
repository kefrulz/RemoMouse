#ifndef CMultitouchBridge_h
#define CMultitouchBridge_h

#include <stdbool.h>
#include <stddef.h>
#include <stdint.h>

typedef void (*RMTouchCallback)(float x, float y, float pressure, uint32_t state,
                                size_t touchCount, void *context);

bool RMStartRemoteTouch(RMTouchCallback callback, void *context);

#endif
