#ifndef CMultitouchBridge_h
#define CMultitouchBridge_h

#include <stdbool.h>
#include <stddef.h>
#include <stdint.h>

typedef void (*RMTouchCallback)(double timestamp, float x, float y,
                                float velocityX, float velocityY,
                                float pressure, float majorAxis,
                                float minorAxis, float density,
                                uint32_t state, size_t touchCount,
                                void *context);

bool RMStartRemoteTouch(RMTouchCallback callback, void *context);
bool RMRestartRemoteTouch(void);

#endif
