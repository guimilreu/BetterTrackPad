#pragma once

#include <CoreFoundation/CoreFoundation.h>

// O MultitouchSupport é um framework privado da Apple, sem documentação. Esta é a estrutura que a comunidade
// mapeou; as funções são buscadas em tempo de execução, em Trackpads.swift.
typedef struct {
  int frame;
  double timestamp;
  int identifier, state, fingerId, handId;
  float x, y, velocityX, velocityY, total, pressure, angle, major, minor;
  float mmX, mmY, mmVelocityX, mmVelocityY;
  int unknown[2];
  float density;
} BTPTouch;

typedef int (*BTPFrameCallback)(void *device, const BTPTouch *touches, int count, double timestamp, int frame);
