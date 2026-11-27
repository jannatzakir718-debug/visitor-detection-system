#include <TensorFlowLite_ESP32.h>
#include "main_functions.h"
#include "detection_responder.h"
#include "image_provider.h"
#include "model_settings.h"
#include "person_detect_model_data.h"
#include "tensorflow/lite/micro/micro_error_reporter.h"
#include "tensorflow/lite/micro/micro_interpreter.h"
#include "tensorflow/lite/micro/micro_mutable_op_resolver.h"
#include "tensorflow/lite/schema/schema_generated.h"

#include "freertos/FreeRTOS.h"
#include "freertos/task.h"

#include <esp_heap_caps.h>
#include "esp_main.h"

#include <WiFi.h>
#include <WiFiClientSecure.h>
#include <HTTPClient.h>
#include <WebServer.h>
#include <esp_camera.h>

#include "app_camera_esp.h"
#include "server_config.h"

const int BUZZER_PIN = 13;
const int LED_PIN    = 12;

const float PERSON_THRESHOLD = 0.95f; // use 0.6f for real use in good light
const unsigned long ALERT_COOLDOWN_MS = 10000;
unsigned long lastAlertTime = 0;

bool monitoringEnabled = true;

WebServer server(80);

namespace {
tflite::ErrorReporter* error_reporter = nullptr;
const tflite::Model* model = nullptr;
tflite::MicroInterpreter* interpreter = nullptr;
TfLiteTensor* input = nullptr;

#ifdef CONFIG_IDF_TARGET_ESP32S3
constexpr int scratchBufSize = 39 * 1024;
#else
constexpr int scratchBufSize = 0;
#endif
constexpr int kTensorArenaSize = 81 * 1024 + scratchBufSize;
static uint8_t *tensor_arena;
}  // namespace

void connectWiFi() {
  WiFi.mode(WIFI_STA);
  WiFi.persistent(false);
  WiFi.setAutoReconnect(true);
  WiFi.setSleep(false);
  WiFi.disconnect(true);
  vTaskDelay(200 / portTICK_PERIOD_MS);
  WiFi.begin(WIFI_SSID, WIFI_PASSWORD);
  //WiFi.setTxPower(WIFI_POWER_8_5dBm);
  TF_LITE_REPORT_ERROR(error_reporter, "Connecting to WiFi...");
  int attempts = 0;
  while (WiFi.status() != WL_CONNECTED && attempts < 60) {
    vTaskDelay(500 / portTICK_PERIOD_MS);
    attempts++;
  }
  if (WiFi.status() == WL_CONNECTED) {
    TF_LITE_REPORT_ERROR(error_reporter, "WiFi connected, IP: %s",
                         WiFi.localIP().toString().c_str());
  } else {
    TF_LITE_REPORT_ERROR(error_reporter, "WiFi connect failed, will keep retrying");
  }
}

void triggerAlert() {
  digitalWrite(LED_PIN, HIGH);
  digitalWrite(BUZZER_PIN, HIGH);
  vTaskDelay(200 / portTICK_PERIOD_MS);
  digitalWrite(LED_PIN, LOW);
  digitalWrite(BUZZER_PIN, LOW);
}

// Starts the camera fresh in JPEG mode. Switching a running camera between
// grayscale and JPEG breaks its frame buffer (cam_hal FB-SIZE errors), so we
// restart the camera each time instead.
bool initCameraJpeg() {
  camera_config_t config;
  memset(&config, 0, sizeof(config));
  config.ledc_channel = LEDC_CHANNEL_0;
  config.ledc_timer = LEDC_TIMER_0;
  config.pin_d0 = CAMERA_PIN_D0;
  config.pin_d1 = CAMERA_PIN_D1;
  config.pin_d2 = CAMERA_PIN_D2;
  config.pin_d3 = CAMERA_PIN_D3;
  config.pin_d4 = CAMERA_PIN_D4;
  config.pin_d5 = CAMERA_PIN_D5;
  config.pin_d6 = CAMERA_PIN_D6;
  config.pin_d7 = CAMERA_PIN_D7;
  config.pin_xclk = CAMERA_PIN_XCLK;
  config.pin_pclk = CAMERA_PIN_PCLK;
  config.pin_vsync = CAMERA_PIN_VSYNC;
  config.pin_href = CAMERA_PIN_HREF;
  config.pin_sscb_sda = CAMERA_PIN_SIOD;
  config.pin_sscb_scl = CAMERA_PIN_SIOC;
  config.pin_pwdn = CAMERA_PIN_PWDN;
  config.pin_reset = CAMERA_PIN_RESET;
  config.xclk_freq_hz = XCLK_FREQ_HZ;
  config.pixel_format = PIXFORMAT_JPEG;
  config.frame_size = FRAMESIZE_QVGA;
  config.jpeg_quality = 12;
  config.fb_count = 1;
  config.fb_location = CAMERA_FB_IN_DRAM;
  config.grab_mode = CAMERA_GRAB_WHEN_EMPTY;
  if (esp_camera_init(&config) != ESP_OK) return false;
  sensor_t *s = esp_camera_sensor_get();
  if (s != nullptr) s->set_vflip(s, 1);
  return true;
}

bool captureAndUpload(float confidence, bool isManual) {
  if (WiFi.status() != WL_CONNECTED) {
    TF_LITE_REPORT_ERROR(error_reporter, "Skipping upload: WiFi not ready");
    return false;
  }

  bool ok = false;

  esp_camera_deinit();
  vTaskDelay(100 / portTICK_PERIOD_MS);

  if (!initCameraJpeg()) {
    TF_LITE_REPORT_ERROR(error_reporter, "JPEG camera start failed");
  } else {
    vTaskDelay(600 / portTICK_PERIOD_MS);  // let exposure settle

    for (int i = 0; i < 3; i++) {  // throw away the first frames
      camera_fb_t *dummy_fb = esp_camera_fb_get();
      if (dummy_fb != nullptr) esp_camera_fb_return(dummy_fb);
      vTaskDelay(100 / portTICK_PERIOD_MS);
    }

    camera_fb_t *fb = esp_camera_fb_get();
    if (fb == nullptr) {
      TF_LITE_REPORT_ERROR(error_reporter, "JPEG capture failed");
    } else {
      if (fb->len < 500 || fb->buf[0] != 0xFF || fb->buf[1] != 0xD8) {
        TF_LITE_REPORT_ERROR(error_reporter, "JPEG frame invalid (%d bytes), skipping", (int) fb->len);
      } else {
        ok = postDetection(fb->buf, fb->len, confidence, isManual);
      }
      esp_camera_fb_return(fb);
    }
    esp_camera_deinit();
  }

  // Back to person-detection (grayscale) mode.
  vTaskDelay(200 / portTICK_PERIOD_MS);
  InitCamera(error_reporter);
  vTaskDelay(300 / portTICK_PERIOD_MS);

  return ok;
}
bool postDetection(uint8_t *jpegBuf, size_t jpegLen, float confidence, bool isManual) {
  const String boundary = "VisitorDetectorBoundary";

  String head;
  head += "--" + boundary + "\r\n";
  head += "Content-Disposition: form-data; name=\"confidence\"\r\n\r\n";
  head += String(confidence, 2) + "\r\n";
  head += "--" + boundary + "\r\n";
  head += "Content-Disposition: form-data; name=\"isManual\"\r\n\r\n";
  head += String(isManual ? "true" : "false") + "\r\n";
  head += "--" + boundary + "\r\n";
  head += "Content-Disposition: form-data; name=\"deviceId\"\r\n\r\n";
  head += "esp32-cam\r\n";
  head += "--" + boundary + "\r\n";
  head += "Content-Disposition: form-data; name=\"photo\"; filename=\"photo.jpg\"\r\n";
  head += "Content-Type: image/jpeg\r\n\r\n";

  String tail = "\r\n--" + boundary + "--\r\n";

  size_t totalLen = head.length() + jpegLen + tail.length();
  uint8_t *body = (uint8_t *) malloc(totalLen);
  if (body == nullptr) {
    TF_LITE_REPORT_ERROR(error_reporter, "Not enough memory to build upload body");
    return false;
  }

  size_t offset = 0;
  memcpy(body + offset, head.c_str(), head.length());
  offset += head.length();
  memcpy(body + offset, jpegBuf, jpegLen);
  offset += jpegLen;
  memcpy(body + offset, tail.c_str(), tail.length());

  WiFiClientSecure client;
  client.setInsecure();

  HTTPClient http;
  String baseUrl = String(SERVER_URL);
  if (baseUrl.endsWith("/")) baseUrl.remove(baseUrl.length() - 1);
  String url = baseUrl + "/detections";
  http.begin(client, url);
  http.addHeader("Content-Type", "multipart/form-data; boundary=" + boundary);
  http.addHeader("x-api-key", SERVER_API_KEY);
  http.setTimeout(35000);

  int httpCode = http.POST(body, totalLen);
  bool ok = httpCode == 200;

  if (ok) {
    TF_LITE_REPORT_ERROR(error_reporter, "Uploaded detection (HTTP %d)", httpCode);
  } else {
    TF_LITE_REPORT_ERROR(error_reporter, "Upload failed (HTTP %d): %s",
                         httpCode, http.getString().c_str());
  }

  http.end();
  free(body);
  return ok;
}

void handleDetection(float person_score_f) {
  if (!monitoringEnabled) return;
  if (person_score_f < PERSON_THRESHOLD) return;

  unsigned long now = millis();
  if (now - lastAlertTime < ALERT_COOLDOWN_MS) return;
  lastAlertTime = now;

  triggerAlert();
  captureAndUpload(person_score_f, false);
}


// Asks the server every ~10s: "am I allowed to alert, and did the app ask for
// a photo?" This also tells the server the camera is online. It replaces the
// old local-IP calls, so the app works from anywhere, not just home WiFi.
unsigned long lastPoll = 0;
const unsigned long POLL_INTERVAL_MS = 10000;

void pollServer() {
  //void
  if (WiFi.status() != WL_CONNECTED) return;

  WiFiClientSecure client;
  client.setInsecure();
  HTTPClient http;
  String baseUrl = String(SERVER_URL);
  if (baseUrl.endsWith("/")) baseUrl.remove(baseUrl.length() - 1);
  if (!http.begin(client, baseUrl + "/device/poll")) return;
  http.addHeader("x-api-key", SERVER_API_KEY);
  http.setTimeout(8000);

  int code = http.GET();
  if (code == 200) {
    String body = http.getString();
    monitoringEnabled = body.indexOf("\"monitoring\":true") >= 0;
    bool captureRequested = body.indexOf("\"capture\":true") >= 0;
    http.end();
    if (captureRequested) {
      TF_LITE_REPORT_ERROR(error_reporter, "App requested a photo");
      captureAndUpload(1.0f, true);
    }
  } else {
    http.end();
  }
}

void handleStatus() {
  String json = String("{\"online\":true,\"monitoring\":") +
                (monitoringEnabled ? "true" : "false") + "}";
  server.send(200, "application/json", json);
}

void handleCapture() {
  bool ok = captureAndUpload(1.0f, true);
  if (ok) {
    server.send(200, "application/json", "{\"status\":\"ok\"}");
  } else {
    server.send(500, "application/json", "{\"status\":\"error\"}");
  }
}

void handleMonitoring() {
  if (server.hasArg("on")) {
    monitoringEnabled = server.arg("on") == "1";
  }
  server.send(200, "application/json",
              String("{\"monitoring\":") + (monitoringEnabled ? "true" : "false") + "}");
}

void setup() {
  static tflite::MicroErrorReporter micro_error_reporter;
  error_reporter = &micro_error_reporter;

  TfLiteStatus init_status = InitCamera(error_reporter);
  if (init_status != kTfLiteOk) {
    TF_LITE_REPORT_ERROR(error_reporter, "InitCamera failed\n");
    return;
  }

  model = tflite::GetModel(g_person_detect_model_data);
  if (model->version() != TFLITE_SCHEMA_VERSION) {
    TF_LITE_REPORT_ERROR(error_reporter,
                         "Model provided is schema version %d not equal "
                         "to supported version %d.",
                         model->version(), TFLITE_SCHEMA_VERSION);
    return;
  }

  if (tensor_arena == NULL) {
    tensor_arena = (uint8_t *) heap_caps_malloc(kTensorArenaSize, MALLOC_CAP_SPIRAM | MALLOC_CAP_8BIT);
  }
  if (tensor_arena == NULL) {
    printf("Couldn't allocate memory of %d bytes\n", kTensorArenaSize);
    return;
  }

  static tflite::MicroMutableOpResolver<5> micro_op_resolver;
  micro_op_resolver.AddAveragePool2D();
  micro_op_resolver.AddConv2D();
  micro_op_resolver.AddDepthwiseConv2D();
  micro_op_resolver.AddReshape();
  micro_op_resolver.AddSoftmax();

  static tflite::MicroInterpreter static_interpreter(
      model, micro_op_resolver, tensor_arena, kTensorArenaSize, error_reporter);
  interpreter = &static_interpreter;

  TfLiteStatus allocate_status = interpreter->AllocateTensors();
  if (allocate_status != kTfLiteOk) {
    TF_LITE_REPORT_ERROR(error_reporter, "AllocateTensors() failed");
    return;
  }

  input = interpreter->input(0);

  pinMode(BUZZER_PIN, OUTPUT);
  pinMode(LED_PIN, OUTPUT);
  digitalWrite(BUZZER_PIN, LOW);
  digitalWrite(LED_PIN, LOW);

  connectWiFi();

  server.on("/status", handleStatus);
  server.on("/capture", handleCapture);
  server.on("/monitoring", handleMonitoring);
  server.begin();
  TF_LITE_REPORT_ERROR(error_reporter, "Local HTTP server started on port 80");
}

void loop() {
  static unsigned long lastWifiTry = 0;
  if (WiFi.status() != WL_CONNECTED && millis() - lastWifiTry > 15000) {
    lastWifiTry = millis();
    WiFi.disconnect();
    WiFi.begin(WIFI_SSID, WIFI_PASSWORD);
  }

  server.handleClient();

  if (millis() - lastPoll > POLL_INTERVAL_MS) {
    lastPoll = millis();
    pollServer();
  }

  if (kTfLiteOk != GetImage(error_reporter, kNumCols, kNumRows, kNumChannels,
                            input->data.int8)) {
    TF_LITE_REPORT_ERROR(error_reporter, "Image capture failed.");
  }

  if (kTfLiteOk != interpreter->Invoke()) {
    TF_LITE_REPORT_ERROR(error_reporter, "Invoke failed.");
  }

  TfLiteTensor* output = interpreter->output(0);

  int8_t person_score = output->data.uint8[kPersonIndex];
  int8_t no_person_score = output->data.uint8[kNotAPersonIndex];

  float person_score_f =
      (person_score - output->params.zero_point) * output->params.scale;
  float no_person_score_f =
      (no_person_score - output->params.zero_point) * output->params.scale;

  RespondToDetection(error_reporter, person_score_f, no_person_score_f);
  handleDetection(person_score_f);

  vTaskDelay(1);
}