(() => {
  const MAX_SIZE_BYTES = 4 * 1024 * 1024;
  const ALLOWED_TYPES = new Set(["image/jpeg", "image/png", "image/webp"]);

  const form = document.getElementById("upload-form");
  const fileInput = document.getElementById("image-input");
  const dropZone = document.getElementById("drop-zone");
  const dropTitle = document.getElementById("drop-title");
  const dropHint = document.getElementById("drop-hint");
  const progressWrap = document.getElementById("progress-wrap");
  const progressBar = document.getElementById("progress-bar");
  const progressLabel = document.getElementById("progress-label");
  const uploadBtn = document.getElementById("upload-btn");
  const resetBtn = document.getElementById("reset-btn");
  const apiUrlInput = document.getElementById("api-url-input");
  const bucketInfo = document.getElementById("bucket-info");
  const statusBadge = document.getElementById("status-badge");
  const feedback = document.getElementById("feedback");
  const results = document.getElementById("results");
  const expiryNote = document.getElementById("expiry-note");
  const originalImg = document.getElementById("original-img");
  const originalLink = document.getElementById("original-link");
  const originalUrlText = document.getElementById("original-url-text");
  const thumbnailImg = document.getElementById("thumbnail-img");
  const thumbnailLink = document.getElementById("thumbnail-link");
  const thumbnailUrlText = document.getElementById("thumbnail-url-text");

  let selectedFile = null;

  function setStatus(text, variant) {
    statusBadge.textContent = text;
    statusBadge.className = `badge badge-${variant}`;
  }

  function showFeedback(message, type) {
    feedback.textContent = message;
    feedback.className = `feedback ${type}`;
    feedback.hidden = false;
  }

  function hideFeedback() {
    feedback.hidden = true;
    feedback.textContent = "";
  }

  function setProgress(percent, label) {
    progressWrap.hidden = false;
    progressBar.style.width = `${percent}%`;
    progressLabel.textContent = label;
  }

  function resetProgress() {
    progressWrap.hidden = true;
    progressBar.style.width = "0%";
    progressLabel.textContent = "0%";
  }

  function isSafeHttpUrl(value) {
    try {
      const parsed = new URL(value);
      return parsed.protocol === "http:" || parsed.protocol === "https:";
    } catch {
      return false;
    }
  }

  function formatBytes(bytes) {
    if (bytes < 1024) return `${bytes} B`;
    if (bytes < 1024 * 1024) return `${(bytes / 1024).toFixed(1)} KB`;
    return `${(bytes / (1024 * 1024)).toFixed(2)} MB`;
  }

  function selectFile(file) {
    hideFeedback();
    resetProgress();
    if (!file) {
      selectedFile = null;
      dropTitle.textContent = "Choose an image or drag and drop it here";
      dropHint.textContent = "Processed server-side by AWS Lambda + Pillow";
      uploadBtn.disabled = true;
      resetBtn.hidden = true;
      return;
    }

    selectedFile = file;
    dropTitle.textContent = file.name;
    dropHint.textContent = `${formatBytes(file.size)} · ${file.type || "unknown MIME type"}`;
    uploadBtn.disabled = !apiUrlInput.value.trim();
    resetBtn.hidden = false;

    // Warn early without blocking submission so server-side validation can also be demonstrated.
    if (file.size > MAX_SIZE_BYTES) {
      showFeedback("Warning: file exceeds 4 MB. The API will reject it with HTTP 413.", "error");
    } else if (file.type && !ALLOWED_TYPES.has(file.type)) {
      showFeedback("Warning: only JPEG, PNG, and WEBP images are accepted by the API.", "error");
    }
  }

  function uploadWithProgress(apiUrl, formData) {
    return new Promise((resolve, reject) => {
      const xhr = new XMLHttpRequest();
      xhr.open("POST", apiUrl);
      xhr.timeout = 45000;

      xhr.upload.onprogress = (event) => {
        if (event.lengthComputable) {
          const pct = Math.min(100, Math.round((event.loaded / event.total) * 100));
          setProgress(pct, pct < 100 ? `Uploading ${pct}%` : "Processing on Lambda...");
        } else {
          setProgress(50, "Uploading...");
        }
      };

      xhr.onload = () => {
        const contentType = xhr.getResponseHeader("Content-Type") || "";
        let data;
        if (contentType.includes("application/json")) {
          try {
            data = JSON.parse(xhr.responseText);
          } catch {
            data = { error: "Invalid JSON response from API." };
          }
        } else {
          data = { error: xhr.responseText };
        }
        resolve({ status: xhr.status, ok: xhr.status >= 200 && xhr.status < 300, data });
      };

      xhr.onerror = () => reject(new Error("Could not reach upload API."));
      xhr.ontimeout = () => reject(new Error("Upload request timed out."));
      xhr.send(formData);
    });
  }

  async function loadRuntimeConfig() {
    try {
      const response = await fetch("./runtime/config.json", { cache: "no-store" });
      if (!response.ok) throw new Error(`HTTP ${response.status}`);
      const config = await response.json();
      if (!config.apiUrl || !isSafeHttpUrl(config.apiUrl)) {
        throw new Error("Missing apiUrl in runtime config");
      }
      apiUrlInput.value = config.apiUrl;
      bucketInfo.textContent = config.bucketName
        ? `Private bucket: ${config.bucketName} (${config.region || "us-east-1"})`
        : "";
      setStatus("API ready", "ready");
    } catch {
      setStatus("Set API URL manually", "warn");
      bucketInfo.textContent =
        "Could not load ./runtime/config.json. Enter your deployed /upload URL above.";
    }
  }

  fileInput.addEventListener("change", () => {
    selectFile(fileInput.files && fileInput.files[0]);
  });

  apiUrlInput.addEventListener("input", () => {
    uploadBtn.disabled = !(selectedFile && apiUrlInput.value.trim());
  });

  ["dragenter", "dragover"].forEach((eventName) => {
    dropZone.addEventListener(eventName, (event) => {
      event.preventDefault();
      dropZone.classList.add("dragover");
    });
  });

  ["dragleave", "drop"].forEach((eventName) => {
    dropZone.addEventListener(eventName, (event) => {
      event.preventDefault();
      dropZone.classList.remove("dragover");
    });
  });

  dropZone.addEventListener("drop", (event) => {
    const file = event.dataTransfer && event.dataTransfer.files && event.dataTransfer.files[0];
    if (file) selectFile(file);
  });

  resetBtn.addEventListener("click", () => {
    fileInput.value = "";
    selectFile(null);
    results.hidden = true;
    originalImg.removeAttribute("src");
    thumbnailImg.removeAttribute("src");
  });

  form.addEventListener("submit", async (event) => {
    event.preventDefault();
    hideFeedback();

    const apiUrl = apiUrlInput.value.trim();
    if (!selectedFile) {
      showFeedback("Please select an image first.", "error");
      return;
    }
    if (!isSafeHttpUrl(apiUrl)) {
      showFeedback("Please configure a valid http:// or https:// upload URL.", "error");
      return;
    }

    const formData = new FormData();
    formData.append("image", selectedFile, selectedFile.name);

    uploadBtn.disabled = true;
    uploadBtn.textContent = "Uploading...";
    results.hidden = true;
    setProgress(0, "Starting upload...");

    try {
      const { status, ok, data } = await uploadWithProgress(apiUrl, formData);
      if (!ok) {
        resetProgress();
        const message = data.error || data.message || `Upload failed (HTTP ${status}).`;
        showFeedback(`HTTP ${status}: ${message}`, "error");
        return;
      }

      if (!isSafeHttpUrl(data.original_url) || !isSafeHttpUrl(data.thumbnail_url)) {
        resetProgress();
        showFeedback("API returned unexpected presigned URL values.", "error");
        return;
      }

      setProgress(100, "Complete");
      originalImg.src = data.original_url;
      originalLink.href = data.original_url;
      originalUrlText.value = data.original_url;

      thumbnailImg.src = data.thumbnail_url;
      thumbnailLink.href = data.thumbnail_url;
      thumbnailUrlText.value = data.thumbnail_url;

      const minutes = Math.round((Number(data.expires_in) || 3600) / 60);
      expiryNote.textContent = `Presigned links expire in ${minutes} minutes`;
      results.hidden = false;
      showFeedback(data.message || "Image uploaded successfully.", "success");
    } catch (err) {
      resetProgress();
      showFeedback(`Network error: ${err.message} Verify the stack is running.`, "error");
    } finally {
      uploadBtn.disabled = !selectedFile;
      uploadBtn.textContent = "Upload image";
    }
  });

  loadRuntimeConfig();
})();
