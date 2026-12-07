# 🚀 Visitor Detection System
### AI-Powered Smart Visitor Monitoring Using ESP32-CAM and TinyML

<p align="center">
  <strong>An intelligent, embedded AI-based visitor detection and notification system.</strong>
</p>

<p align="center">
  <img src="https://img.shields.io/badge/Platform-ESP32--CAM-blue?style=for-the-badge" />
  <img src="https://img.shields.io/badge/AI-TinyML-purple?style=for-the-badge" />
  <img src="https://img.shields.io/badge/Mobile-Flutter-02569B?style=for-the-badge" />
  <img src="https://img.shields.io/badge/Backend-Node.js-green?style=for-the-badge" />
</p>

<p align="center">
  <a href="#overview">Overview</a> •
  <a href="#features">Features</a> •
  <a href="#architecture">Architecture</a> •
  <a href="#technologies">Technologies</a> •
  <a href="#installation">Installation</a>
</p>

---

## 📌 Overview

The **Visitor Detection System** is an AI-powered smart monitoring solution developed as a final-year Diploma in Information Technology project at Raffles University.

The system uses an ESP32-CAM module integrated with a lightweight TinyML person-detection model to identify the presence of a person.

When a person is detected, the camera captures an image and sends it to a cloud-connected backend. The system stores detection records and photographs using Firebase and sends push notifications to an Android application.

The application allows the owner to monitor camera status, view detection history, access captured photographs, and control monitoring remotely.

The project demonstrates the integration of **Embedded Systems, Artificial Intelligence, Cloud Computing, Backend Development, and Mobile Application Development.**

## ✨ Key Features

- 🤖 **AI Person Detection:** Uses TensorFlow Lite Micro for on-device person detection.
- 📷 **Automatic Image Capture:** Captures a photograph when a person is detected.
- ☁️ **Cloud Integration:** Stores detection records and photographs using Firebase Firestore.
- 🔔 **Push Notifications:** Sends notifications to the Android application through Firebase Cloud Messaging.
- 📱 **Android Application:** Provides a mobile interface for monitoring and managing the system.
- 📊 **Detection History:** Allows users to review previous detection records.
- 🎛️ **Remote Monitoring Control:** Enables monitoring to be switched on or off through the application.
- 📸 **Manual Photo Request:** Allows the user to request a photograph remotely.
- 🔐 **API Protection:** Uses an API key to protect device and control endpoints.

## 🏗️ System Architecture

The system connects embedded hardware, an AI detection model, a cloud backend, and a mobile application.

```mermaid
flowchart TD
    A[ESP32-CAM] --> B[TinyML Person Detection]
    B --> C{Person Detected?}
    C -->|Yes| D[Capture Photograph]
    C -->|No| B
    D --> E[Node.js Express Server]
    E --> F[Firebase Firestore]
    E --> G[Firebase Cloud Messaging]
    G --> H[Flutter Android Application]
    F --> H
```

### System Workflow

1. The ESP32-CAM captures image frames.
2. The TinyML model processes the image for person detection.
3. When the detection confidence meets the configured threshold, the camera captures a photograph.
4. The image and detection information are transmitted to the backend server.
5. The backend stores the photograph and detection record in Firebase Firestore.
6. Firebase Cloud Messaging sends a push notification to the Android application.
7. The user can view the latest detection, photographs, and history through the application.

## 🛠️ Technologies Used

| Category | Technology |
|---|---|
| Microcontroller | ESP32-CAM (AI-Thinker) |
| AI / Machine Learning | TensorFlow Lite Micro |
| Programming | C++ / Arduino |
| Backend | Node.js |
| Backend Framework | Express.js |
| Mobile Development | Flutter / Dart |
| Database | Firebase Cloud Firestore |
| Notifications | Firebase Cloud Messaging |
| Deployment | Render |
| Version Control | Git / GitHub |

## 🧠 AI Model

The project implements a lightweight person-detection model designed for embedded deployment.

**Model configuration:**
- Input resolution: 96 × 96 pixels
- Input format: Grayscale
- Inference: On-device using TensorFlow Lite Micro
- Detection threshold: 0.95

The model allows the ESP32-CAM to perform person detection locally instead of continuously sending images to an external AI service.

## 📱 Mobile Application

The Flutter Android application acts as the main user interface for the monitoring system.

**Application functionality:**
- View camera connection status.
- Check monitoring status.
- View the latest captured photograph.
- Browse detection history.
- View detection labels and confidence information.
- Enable or disable monitoring.
- Request a photograph from the camera.

## 🔌 Hardware Components

| Component | Purpose |
|---|---|
| ESP32-CAM AI-Thinker | Image capture and processing |
| USB-to-Serial Programmer | Uploading firmware and programming |
| LED Indicator | Visual status indication |
| Buzzer | Audible alert indication |
| Wi-Fi Network | Communication with the backend |

## 📂 Repository Structure

```text
visitor-detection-system/
│
├── app/
│   └── Flutter Android application
│
├── camera/
│   └── ESP32-CAM firmware and configuration
│
├── .env.example
├── .gitignore
├── index.js
├── package.json
└── README.md
```

## ⚙️ Installation

### Prerequisites

Before setting up the project, make sure you have:

- Arduino IDE with ESP32 board support.
- Node.js and npm.
- Flutter SDK and Dart.
- Android Studio or Visual Studio Code.
- A Firebase project.
- A Render account (for cloud deployment).

### 1. Clone the Repository

```bash
git clone https://github.com/jannatzakir718-debug/visitor-detection-system.git

cd visitor-detection-system
```

### 2. Backend Setup

Install the backend dependencies:

```bash
npm install
```

Create your environment configuration using the provided example:

```bash
cp .env.example .env
```

Configure the required environment variables, including:

- API_KEY
- FIREBASE_SERVICE_ACCOUNT_JSON
- PUBLIC_URL

Use your own Firebase service account credentials and API secret.

Start the server:

```bash
node index.js
```

### 3. ESP32-CAM Setup

1. Open the `camera/` directory.
2. Open the Arduino firmware in Arduino IDE.
3. Copy `server_config.example.h` to `server_config.h`.
4. Configure your Wi-Fi credentials and backend settings.
5. Connect the ESP32-CAM using a compatible USB-to-Serial programmer.
6. Select the correct ESP32 board and upload the firmware.

### 4. Flutter Application Setup

Open the `app/` directory in your development environment.

Install Flutter dependencies:

```bash
flutter pub get
```

Configure your own Firebase project and add the required Firebase configuration files:

- `google-services.json`
- `firebase_options.dart`

Run the application on a compatible Android device:

```bash
flutter run
```

**Note:** Firebase configuration, API credentials, Wi-Fi passwords, and other private settings must be supplied by the developer. They are intentionally excluded from this repository.

## 🔒 Security and Configuration

Sensitive credentials are not included in the public repository.

The project uses:
- API key authentication for protected backend endpoints.
- Environment variables for backend configuration.
- Firebase service account credentials for server-side Firebase access.
- Separate Firebase configuration for the Android application.

Always use your own credentials and keep private configuration files out of GitHub.

## ⚠️ Current Limitations

- Supports one ESP32-CAM device and one owner.
- Android application only; no iOS version.
- Does not provide live video streaming.
- Requires a 2.4 GHz Wi-Fi connection and internet access for cloud functionality.
- Free Render hosting may introduce a delay when the server wakes from inactivity.
- No dedicated night-vision or weatherproof hardware support.

## 🔮 Future Improvements

- Support multiple cameras and users.
- Develop an iOS application.
- Improve detection accuracy and reduce false detections.
- Introduce live camera monitoring.
- Add advanced detection analytics and reporting.
- Improve offline functionality.
## 🎥 Project Demonstration

Watch my Visitor Detection System in action!

▶️ [Watch the Full Project Demonstration on YouTube (https://youtu.be/jM9a80u96iw)

The video demonstrates the complete hardware setup, ESP32-CAM person detection, and mobile application notifications when a visitor is detected.
