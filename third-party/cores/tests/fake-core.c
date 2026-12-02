/*
 * A libretro Core that runs a few frames and then fails the way a real build
 * could, for screen-faults.sh. One build per fault, chosen with -D:
 *
 *   (none)        draws and plays every frame, saves and loads its state
 *   FAULT_CRASH   writes to address 0 (SIGSEGV), 10 frames after it starts
 *                 or loads a savestate
 *   FAULT_HANG    loops forever, as late
 *   FAULT_REFUSE  refuses every savestate
 *   FAULT_MEMORY  touches 80 MB more than the others when it starts
 *
 * The few libretro declarations it needs are written out here, from
 * libretro.h (API version 1), so that it builds with nothing but a compiler.
 */
#include <stdbool.h>
#include <stddef.h>
#include <stdint.h>
#include <stdlib.h>
#include <string.h>

#define RETRO_API_VERSION 1
#define RETRO_ENVIRONMENT_SET_SUPPORT_NO_GAME 18
#define RETRO_REGION_NTSC 0

struct retro_system_info {
	const char *library_name;
	const char *library_version;
	const char *valid_extensions;
	bool need_fullpath;
	bool block_extract;
};

struct retro_game_geometry {
	unsigned base_width, base_height, max_width, max_height;
	float aspect_ratio;
};

struct retro_system_timing {
	double fps, sample_rate;
};

struct retro_system_av_info {
	struct retro_game_geometry geometry;
	struct retro_system_timing timing;
};

struct retro_game_info {
	const char *path;
	const void *data;
	size_t size;
	const char *meta;
};

typedef bool (*retro_environment_t)(unsigned cmd, void *data);
typedef void (*retro_video_refresh_t)(const void *data, unsigned width, unsigned height, size_t pitch);
typedef void (*retro_audio_sample_t)(int16_t left, int16_t right);
typedef size_t (*retro_audio_sample_batch_t)(const int16_t *data, size_t frames);
typedef void (*retro_input_poll_t)(void);
typedef int16_t (*retro_input_state_t)(unsigned port, unsigned device, unsigned index, unsigned id);

#define WIDTH 320
#define HEIGHT 224
#define SAMPLES 735

static retro_video_refresh_t video;
static retro_audio_sample_batch_t audio;
static retro_input_poll_t poll_input;
static uint16_t screen[WIDTH * HEIGHT];
static int16_t sound[2 * SAMPLES];
static unsigned frame;
/* Frames run since the start or the last savestate loaded. */
static unsigned ran;

void retro_set_environment(retro_environment_t cb)
{
	bool yes = true;
	cb(RETRO_ENVIRONMENT_SET_SUPPORT_NO_GAME, &yes);
}
void retro_set_video_refresh(retro_video_refresh_t cb) { video = cb; }
void retro_set_audio_sample(retro_audio_sample_t cb) { (void)cb; }
void retro_set_audio_sample_batch(retro_audio_sample_batch_t cb) { audio = cb; }
void retro_set_input_poll(retro_input_poll_t cb) { poll_input = cb; }
void retro_set_input_state(retro_input_state_t cb) { (void)cb; }

void retro_init(void)
{
#ifdef FAULT_MEMORY
	size_t size = 80u << 20;
	volatile char *big = malloc(size);
	for (size_t i = 0; i < size; i += 4096)
		big[i] = (char)i;
#endif
}
void retro_deinit(void) {}
unsigned retro_api_version(void) { return RETRO_API_VERSION; }

void retro_get_system_info(struct retro_system_info *info)
{
	memset(info, 0, sizeof *info);
	info->library_name = "fake";
	info->library_version = "1";
	info->valid_extensions = "md";
}

void retro_get_system_av_info(struct retro_system_av_info *info)
{
	memset(info, 0, sizeof *info);
	info->geometry.base_width = info->geometry.max_width = WIDTH;
	info->geometry.base_height = info->geometry.max_height = HEIGHT;
	info->timing.fps = 60.0;
	info->timing.sample_rate = 44100.0;
}

void retro_set_controller_port_device(unsigned port, unsigned device) { (void)port; (void)device; }
void retro_reset(void) { frame = 0; }

void retro_run(void)
{
#ifdef FAULT_CRASH
	if (ran == 10)
		*(volatile int *)0 = 1;
#endif
#ifdef FAULT_HANG
	if (ran == 10)
		for (;;)
			__asm__ volatile("");
#endif
	poll_input();
	for (unsigned i = 0; i < WIDTH * HEIGHT; i++)
		screen[i] = (uint16_t)(i + frame);
	video(screen, WIDTH, HEIGHT, 2 * WIDTH);
	for (unsigned i = 0; i < 2 * SAMPLES; i++)
		sound[i] = (int16_t)(i * frame);
	audio(sound, SAMPLES);
	frame++;
	ran++;
}

size_t retro_serialize_size(void) { return 64; }

bool retro_serialize(void *data, size_t size)
{
	memset(data, 0, size);
	memcpy(data, &frame, sizeof frame);
	return true;
}

bool retro_unserialize(const void *data, size_t size)
{
#ifdef FAULT_REFUSE
	(void)data;
	(void)size;
	return false;
#else
	if (size < sizeof frame)
		return false;
	memcpy(&frame, data, sizeof frame);
	ran = 0;
	return true;
#endif
}

void retro_cheat_reset(void) {}
void retro_cheat_set(unsigned index, bool enabled, const char *code) { (void)index; (void)enabled; (void)code; }
bool retro_load_game(const struct retro_game_info *game) { (void)game; return true; }
bool retro_load_game_special(unsigned type, const struct retro_game_info *info, size_t num)
{
	(void)type;
	(void)info;
	(void)num;
	return false;
}
void retro_unload_game(void) {}
unsigned retro_get_region(void) { return RETRO_REGION_NTSC; }
void *retro_get_memory_data(unsigned id) { (void)id; return NULL; }
size_t retro_get_memory_size(unsigned id) { (void)id; return 0; }
