#define _DEFAULT_SOURCE
#include <stdio.h>
#include <unistd.h>
#include <stdbool.h>
#include <stdint.h>
#include <math.h>

#define SDL_MAIN_HANDLED
#include <SDL2/SDL.h>
#include "lvgl.h"
#include "ui.h"
#include "pid.h"
#include "lib_digital_dash.h"
#include "ke_config.h"

extern GAUGE_DATA ui_gauge_data[MAX_VIEWS][MAX_GAUGES_PER_VIEW];

/* Mock EEPROM storage in RAM */
static uint8_t sim_eeprom[8192] = {0};

static uint8_t sim_eeprom_read(uint16_t addr)
{
    if (addr < sizeof(sim_eeprom)) {
        return sim_eeprom[addr];
    }
    return 0xFF;
}

static void sim_eeprom_write(uint16_t addr, uint8_t data)
{
    if (addr < sizeof(sim_eeprom)) {
        sim_eeprom[addr] = data;
    }
}

static uint8_t dummy_ecu_tx(uint8_t d[], uint8_t len) { return 1; }
static void dummy_host_ctrl(HOST_PWR_STATE state) {}
static void dummy_set_backlight(uint8_t b) {}
static void dummy_filter(uint16_t id, uint8_t enable) {}
static bool dummy_bg_save(char* b, uint32_t s, uint8_t idx) { return true; }
static int dummy_esp32_tx(uint8_t d[], uint32_t len) { return 1; }
static bool dummy_splash_override(void) { return true; }
static void dummy_bootloader_activate(void) {}

static void setup_sim_config(void)
{
    // View 0
    set_view_enable(0, VIEW_STATE_ENABLED, true);
    set_view_num_gauges(0, 3, true);
    set_view_background(0, VIEW_BACKGROUND_USER1, true);
    set_view_gauge_theme(0, 0, GAUGE_THEME_LINEAR, true);
    set_view_gauge_theme(0, 1, GAUGE_THEME_STOCK_ST, true);
    set_view_gauge_theme(0, 2, GAUGE_THEME_DIGITAL, true);

    set_view_gauge_pid(0, 0, MODE1_ENGINE_SPEED_UUID, true);
    set_view_gauge_units(0, 0, PID_UNITS_RPM, true);

    set_view_gauge_pid(0, 1, CALC1_BOOST_VACUUM_UUID, true);
    set_view_gauge_units(0, 1, PID_UNITS_PSI, true);

    set_view_gauge_pid(0, 2, MODE1_OIL_TEMP_UUID, true);
    set_view_gauge_units(0, 2, PID_UNITS_FAHRENHEIT, true);
}

int main(void)
{
    printf("Starting Digital Dash LVGL Simulator...\n");

    /* 1. Initialize EEPROM Handlers */
    settings_setReadHandler(sim_eeprom_read);
    settings_setWriteHandler(sim_eeprom_write);

    /* 2. Initialize LVGL */
    lv_init();

    /* 3. Create an SDL window (1024 x 200 matches the physical dash display) */
    lv_sdl_window_create(1024, 200);
    lv_sdl_mouse_create();
    lv_sdl_keyboard_create();

    /* 4. Initialize Digital Dash framework */
    DIGITALDASH_CONFIG config;
    config.dd_ecu_tx              = &dummy_ecu_tx;
    config.dd_host_ctrl           = &dummy_host_ctrl;
    config.dd_set_backlight       = &dummy_set_backlight;
    config.dd_filter              = &dummy_filter;
    config.dd_background_save     = &dummy_bg_save;
    config.dd_ke_tx               = &dummy_esp32_tx;
    config.dd_splash_override     = &dummy_splash_override;
    config.dd_bootloader_activate = &dummy_bootloader_activate;

    digitaldash_init(&config);
    setup_sim_config();

    /* 5. Build the LVGL UI */
    build_ui();
    //skip_splash();

    printf("Digital Dash UI running.\n");

    float t = 0.0f;
    uint32_t sim_timestamp = 1;

    while (1) {
        t += 0.04f;

        // Gauge 0: RPM (Linear)
        if (ui_gauge_data[0][0].pid) {
            ui_gauge_data[0][0].pid->pid_value = 3500.0f + 2500.0f * sinf(t);
            ui_gauge_data[0][0].pid->timestamp = sim_timestamp;
        }

        // Gauge 1: Boost (Stock ST)
        if (ui_gauge_data[0][1].pid) {
            ui_gauge_data[0][1].pid->pid_value = 10.0f + 12.0f * sinf(t * 1.5f);
            ui_gauge_data[0][1].pid->timestamp = sim_timestamp;
        }

        // Gauge 2: Oil Temp (Digital)
        if (ui_gauge_data[0][2].pid) {
            ui_gauge_data[0][2].pid->pid_value = 195.0f + 15.0f * cosf(t * 0.3f);
            ui_gauge_data[0][2].pid->timestamp = sim_timestamp;
        }

        sim_timestamp++;

        ui_service();
        uint32_t sleep_time = lv_timer_handler();
        if (sleep_time == 0) sleep_time = 5;
        SDL_Delay(sleep_time);
        ui_tick();
    }

    return 0;
}
