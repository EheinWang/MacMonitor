#pragma once
#include <stdint.h>
#include <stdbool.h>

typedef struct HardwareReader HardwareReader;
typedef struct {
    double cpuWatts, gpuWatts, systemWatts, cpuTemp, gpuTemp, gpuPercent;
    bool cpuCLPC, gpuCLPC;
} HardwareSample;
HardwareReader *hardwareOpen(void);
void hardwareClose(HardwareReader *reader);
HardwareSample hardwareRead(HardwareReader *reader);
bool interfaceBytes(unsigned index, uint64_t *received, uint64_t *sent);
