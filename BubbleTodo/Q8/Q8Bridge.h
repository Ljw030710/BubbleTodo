#ifndef BUBBLETODO_Q8_BRIDGE_H
#define BUBBLETODO_Q8_BRIDGE_H
#include <stdint.h>
#include <stddef.h>
#ifdef __cplusplus
extern "C" {
#endif
typedef struct BTQ8Job BTQ8Job;
BTQ8Job *btq8_create(void);
void btq8_cancel(BTQ8Job *job);
void btq8_destroy(BTQ8Job *job);
// Load both components and create the real inference context before activating a pair.
int btq8_probe(const char *modelPath, const char *visionPath);
// Synchronous, once per screenshot. Input uses top-down RGBA8, no file I/O for images.
// 0 success, 1 cancelled, 2 weights, 3 context, 4 image, 5 length, 6 inference.
int btq8_run(BTQ8Job *job, const char *modelPath, const char *visionPath,
             const char *prompt, const uint8_t *pixels, size_t byteCount,
             int width, int height, char *json, size_t capacity);
#ifdef __cplusplus
}
#endif
#endif // BUBBLETODO_Q8_BRIDGE_H
