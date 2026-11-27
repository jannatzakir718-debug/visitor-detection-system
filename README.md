\# Visitor Detection System Using ESP32-CAM and TinyML



Final year project, Raffles University.



\## Folders

\- camera/  Arduino code for the ESP32-CAM (person detection with TensorFlow Lite Micro, photo upload)

\- app/     Flutter Android app (camera status, latest photo, history, labels, monitoring switch, take photo now)

\- index.js and package.json (this folder): Node.js and Express server that saves photos in Firestore and sends push notifications with Firebase Cloud Messaging



\## How it works

ESP32-CAM -> server (Render) -> Firestore + Firebase Cloud Messaging -> Android app



\## Not included (secrets)

WiFi name and password, the API key, the Firebase service account key, google-services.json and firebase\_options.dart are not in this repository.

\- Camera: copy camera/server\_config.example.h to server\_config.h and fill in your own values.

\- Server: copy .env.example to .env and fill in your own values.

\- App: create your own Firebase project and add google-services.json and firebase\_options.dart.

