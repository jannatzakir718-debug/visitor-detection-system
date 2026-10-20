require("dotenv").config();
const express = require("express");
const cors = require("cors");
const multer = require("multer");
const crypto = require("crypto");
const admin = require("firebase-admin");

const PORT = process.env.PORT || 3000;
const API_KEY = process.env.API_KEY || "change-this-to-your-own-secret";

// ---- Firebase Admin: push notifications + Firestore storage (both free,
// no card needed). Render's own disk is wiped on every restart, so all
// detections and photos are kept in Firestore instead. ----
let firebaseReady = false;
let db = null;
let lastStorageError = null;
try {
  const raw = process.env.FIREBASE_SERVICE_ACCOUNT_JSON;
  if (raw) {
    const serviceAccount = JSON.parse(raw);
    admin.initializeApp({ credential: admin.credential.cert(serviceAccount) });
    firebaseReady = true;
    db = admin.firestore();
    console.log("Firebase Admin initialized - push + Firestore enabled.");
  } else {
    console.warn("FIREBASE_SERVICE_ACCOUNT_JSON not set - running with temporary memory storage only.");
  }
} catch (err) {
  console.error("Failed to initialize Firebase Admin:", err.message);
}

// ---- Storage layer ----
// `cache` holds the newest detections in memory so the app's frequent
// refreshes don't each cost Firestore reads (free plan: 50k reads/day).
let cache = null;
const memoryPhotos = new Map(); // fallback if Firestore is unavailable
const photoCache = new Map();   // small LRU of recently viewed photos
const PHOTO_CACHE_MAX = 20;

function rememberPhoto(id, buf) {
  photoCache.set(id, buf);
  if (photoCache.size > PHOTO_CACHE_MAX) {
    photoCache.delete(photoCache.keys().next().value);
  }
}

async function loadCache() {
  if (cache) return cache;
  cache = [];
  if (!db) return cache;
  try {
    const snap = await db.collection("detections").orderBy("timestamp", "desc").limit(100).get();
    cache = snap.docs.map((d) => d.data());
    lastStorageError = null;
  } catch (err) {
    lastStorageError = err.message;
    console.error("Could not read detections from Firestore:", err.message);
  }
  return cache;
}

async function saveDetection(detection, photoBuf) {
  const list = await loadCache();
  list.unshift(detection);
  if (list.length > 100) list.length = 100;
  rememberPhoto(detection.id, photoBuf);
  if (!db) {
    memoryPhotos.set(detection.id, photoBuf);
    return;
  }
  try {
    await db.collection("photos").doc(detection.id).set({ data: photoBuf });
    await db.collection("detections").doc(detection.id).set(detection);
    lastStorageError = null;
  } catch (err) {
    lastStorageError = err.message;
    memoryPhotos.set(detection.id, photoBuf);
    console.error("Could not save to Firestore (kept in memory only):", err.message);
  }
}

async function loadPhoto(id) {
  if (photoCache.has(id)) return photoCache.get(id);
  if (memoryPhotos.has(id)) return memoryPhotos.get(id);
  if (!db) return null;
  try {
    const doc = await db.collection("photos").doc(id).get();
    if (!doc.exists) return null;
    const buf = Buffer.from(doc.data().data);
    rememberPhoto(id, buf);
    return buf;
  } catch (err) {
    console.error("Could not read photo from Firestore:", err.message);
    return null;
  }
}

async function removeDetection(id) {
  const list = await loadCache();
  const i = list.findIndex((d) => d.id === id);
  if (i >= 0) list.splice(i, 1);
  photoCache.delete(id);
  memoryPhotos.delete(id);
  if (!db) return;
  try {
    await db.collection("detections").doc(id).delete();
    await db.collection("photos").doc(id).delete();
  } catch (err) {
    console.error("Could not delete from Firestore:", err.message);
  }
}

// ---- Camera state, shared between the app and the ESP32 ----
// The ESP32 calls GET /device/poll every ~10s. That tells the server the
// camera is online, and the reply says whether monitoring is on and whether
// the app asked for a photo right now. lastSeen is kept in memory only (no
// database write every 10s); the monitoring switch is saved so it survives
// a restart.
const device = { monitoring: true, lastSeen: 0, pendingCapture: false };
const ONLINE_WINDOW_MS = 35 * 1000;

async function loadDeviceState() {
  if (!db) return;
  try {
    const doc = await db.collection("state").doc("device").get();
    if (doc.exists && typeof doc.data().monitoring === "boolean") {
      device.monitoring = doc.data().monitoring;
    }
  } catch (err) {
    console.error("Could not load device state:", err.message);
  }
}
loadDeviceState();

// ---- Push notification ----
async function sendPushNotification(detection) {
  if (!firebaseReady) return;
  try {
    const confidencePct = Math.round((detection.confidence || 0) * 100);
    await admin.messaging().send({
      topic: "detections",
      notification: {
        title: "Visitor Detected",
        body: confidencePct > 0
          ? `A person was detected (${confidencePct}% confidence).`
          : "A person was detected.",
      },
      data: {
        photoUrl: detection.photoUrl,
        confidence: String(detection.confidence || 0),
        detectionId: detection.id,
      },
      android: {
        priority: "high",
        notification: { channelId: "detections_channel" },
      },
    });
    console.log("Push sent for detection", detection.id);
  } catch (err) {
    console.error("Push notification failed:", err.message);
  }
}

// ---- App ----
const app = express();
app.set("trust proxy", true); // Render sits behind a proxy; keeps photo links https
app.use(cors());
app.use(express.json());

const upload = multer({
  storage: multer.memoryStorage(),
  limits: { fileSize: 700 * 1024 }, // Firestore documents max out at 1 MB
});

function requireApiKey(req, res, next) {
  const key = req.header("x-api-key") || req.query.key;
  if (key !== API_KEY) {
    return res.status(401).json({ error: "Invalid or missing API key" });
  }
  next();
}

function publicUrlFor(req) {
  return process.env.PUBLIC_URL || `${req.protocol}://${req.get("host")}`;
}

app.get("/", (req, res) => {
  res.json({ status: "ok", service: "visitor-detector-server" });
});

app.get("/health", (req, res) => {
  res.json({
    status: "ok",
    firebaseReady,
    storage: db ? (lastStorageError ? "firestore-error" : "firestore") : "memory",
    storageError: lastStorageError,
  });
});

// ESP32 -> server heartbeat. Returns what the camera should do.
app.get("/device/poll", requireApiKey, (req, res) => {
  device.lastSeen = Date.now();
  const capture = device.pendingCapture;
  device.pendingCapture = false;
  res.json({ monitoring: device.monitoring, capture });
});

// App -> server: is the camera online, and is monitoring on?
app.get("/device/status", (req, res) => {
  const online = Date.now() - device.lastSeen < ONLINE_WINDOW_MS;
  res.json({
    online,
    monitoring: device.monitoring,
    lastSeen: device.lastSeen ? new Date(device.lastSeen).toISOString() : null,
  });
});

// App -> server: turn monitoring on/off.
app.post("/device/monitoring", requireApiKey, async (req, res) => {
  device.monitoring = !!req.body && (req.body.on === true || req.body.on === "true" || req.body.on === 1);
  res.json({ status: "ok", monitoring: device.monitoring });
  if (db) {
    try {
      await db.collection("state").doc("device").set({ monitoring: device.monitoring });
    } catch (err) {
      console.error("Could not save device state:", err.message);
    }
  }
});

// App -> server: ask the camera to take a photo on its next poll.
app.post("/device/capture", requireApiKey, (req, res) => {
  device.pendingCapture = true;
  res.json({ status: "ok" });
});

// ESP32 posts here: multipart/form-data with field "photo" (the JPEG)
// plus optional fields confidence, isManual, deviceId.
app.post("/detections", requireApiKey, (req, res) => {
  upload.single("photo")(req, res, async (err) => {
    if (err) {
      return res.status(400).json({ error: err.message });
    }
    if (!req.file) {
      return res.status(400).json({ error: "Missing 'photo' file field" });
    }

    const id = crypto.randomUUID();
    const detection = {
      id,
      photoUrl: `${publicUrlFor(req)}/photos/${id}.jpg`,
      timestamp: new Date().toISOString(),
      confidence: parseFloat(req.body.confidence) || 0,
      isManual: req.body.isManual === "true" || req.body.isManual === "1",
      deviceId: req.body.deviceId || "esp32-cam",
    };

    await saveDetection(detection, req.file.buffer);
    res.json({ status: "ok", detection });
    sendPushNotification(detection);
  });
});

app.get("/photos/:file", async (req, res) => {
  const id = req.params.file.replace(/\.jpg$/i, "");
  const buf = await loadPhoto(id);
  if (!buf) return res.status(404).send("Photo not found");
  res.set("Cache-Control", "public, max-age=86400");
  res.type("image/jpeg").send(buf);
});

// App polls this for the history list / latest photo.
app.get("/detections", async (req, res) => {
  const limit = Math.min(parseInt(req.query.limit, 10) || 50, 100);
  const list = await loadCache();
  res.json(list.slice(0, limit));
});

app.delete("/detections/:id", requireApiKey, async (req, res) => {
  await removeDetection(req.params.id);
  res.json({ status: "ok" });
});

app.listen(PORT, () => {
  console.log(`Visitor Detector server listening on port ${PORT}`);
});
