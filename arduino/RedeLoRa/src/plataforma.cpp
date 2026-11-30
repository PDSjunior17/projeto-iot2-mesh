#ifdef ARDUINO

#include "plataforma.h"

#include <Arduino.h>

namespace redelora {

uint32_t agoraMs() { return millis(); }
uint32_t aleatorio32() { return esp_random(); }

}  // namespace redelora

#endif  // ARDUINO
