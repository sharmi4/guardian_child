const { onRequest } = require("firebase-functions/v2/https");
const { google } = require("googleapis");
const fs = require("fs");
const os = require("os");
const path = require("path");

const serviceAccount = require("./drive-service-account.json");

exports.uploadFileToDrive = onRequest(async (req, res) => {
  try {
    const auth = new google.auth.GoogleAuth({
      credentials: serviceAccount,
      scopes: ["https://www.googleapis.com/auth/drive.file"],
    });

    const drive = google.drive({ version: "v3", auth });

    const tempFilePath = path.join(os.tmpdir(), "test.txt");
    fs.writeFileSync(tempFilePath, "Hello from Firebase!");

    const response = await drive.files.create({
      requestBody: { name: "firebase_test.txt" },
      media: {
        mimeType: "text/plain",
        body: fs.createReadStream(tempFilePath),
      },
    });

    res.json({ success: true, fileId: response.data.id });
  } catch (error) {
    res.status(500).json({ error: error.message });
  }
});
