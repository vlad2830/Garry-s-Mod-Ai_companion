import glob
import json
import os
import time
import urllib.error
import urllib.request

SCRIPT_DIR = os.path.dirname(os.path.abspath(__file__))
DATA_DIR = os.path.normpath(os.path.join(SCRIPT_DIR, "..", "..", "..", "data", "ai_companion"))

# --- Load .env from project root ---
ENV_PATH = os.path.normpath(os.path.join(SCRIPT_DIR, "..", ".env"))
if os.path.isfile(ENV_PATH):
    with open(ENV_PATH, "r", encoding="utf-8") as f:
        for line in f:
            line = line.strip()
            if not line or line.startswith("#") or "=" not in line:
                continue
            key, val = line.split("=", 1)
            key = key.strip()
            val = val.strip().strip('"').strip("'")
            if key and key not in os.environ:
                os.environ[key] = val

# --- Provider configuration ---
AI_PROVIDER = os.environ.get("AI_PROVIDER", "local").strip().lower()

if AI_PROVIDER == "tokenwave":
    TOKENWAVE_API_KEY = os.environ.get("TOKENWAVE_API_KEY", "")
    TOKENWAVE_BASE_URL = os.environ.get("TOKENWAVE_BASE_URL", "https://tokenwave.ru/v1").rstrip("/")
    TOKENWAVE_MODEL = os.environ.get("TOKENWAVE_MODEL", "gpt-6-luna")
    LM_URL = TOKENWAVE_BASE_URL + "/chat/completions"
    DEFAULT_MODEL = TOKENWAVE_MODEL
    USE_AUTH = True
    if not TOKENWAVE_API_KEY:
        print("[AI Companion Bridge] WARNING: AI_PROVIDER=tokenwave but TOKENWAVE_API_KEY is empty!")
else:
    LM_URL = os.environ.get("AI_COMPANION_LM_URL", "http://127.0.0.1:1234/v1/chat/completions")
    DEFAULT_MODEL = None
    USE_AUTH = False

os.makedirs(DATA_DIR, exist_ok=True)

print("[AI Companion Bridge] Ready")
print("[AI Companion Bridge] Data folder:", DATA_DIR)
print("[AI Companion Bridge] Provider:", AI_PROVIDER)
print("[AI Companion Bridge] Endpoint:", LM_URL)
if DEFAULT_MODEL:
    print("[AI Companion Bridge] Default model:", DEFAULT_MODEL)
print("[AI Companion Bridge] Waiting for requests...")

while True:
    for path in glob.glob(os.path.join(DATA_DIR, "pending_*.json")):
        name = os.path.basename(path)
        req_id = name[len("pending_"):-len(".json")]

        try:
            with open(path, "r", encoding="utf-8") as handle:
                body = handle.read()

            # Override model in the request body when a default is configured
            if DEFAULT_MODEL:
                try:
                    req_data = json.loads(body)
                    req_data["model"] = DEFAULT_MODEL
                    body = json.dumps(req_data, ensure_ascii=False)
                except (json.JSONDecodeError, KeyError):
                    pass

            headers = {"Content-Type": "application/json"}
            if USE_AUTH and TOKENWAVE_API_KEY:
                headers["Authorization"] = "Bearer " + TOKENWAVE_API_KEY

            request = urllib.request.Request(
                LM_URL,
                data=body.encode("utf-8"),
                headers=headers,
                method="POST",
            )

            with urllib.request.urlopen(request, timeout=120) as response:
                result = response.read().decode("utf-8")

            # Atomic write: write to temp file, then rename
            response_path = os.path.join(DATA_DIR, "response_" + req_id + ".json")
            tmp_path = response_path + ".tmp"
            with open(tmp_path, "w", encoding="utf-8") as handle:
                handle.write(result)
            os.replace(tmp_path, response_path)

            os.remove(path)
            print("[OK]", req_id)

        except urllib.error.HTTPError as err:
            error_body = err.read().decode("utf-8", errors="replace")
            error_path = os.path.join(DATA_DIR, "error_" + req_id + ".txt")
            tmp_path = error_path + ".tmp"
            with open(tmp_path, "w", encoding="utf-8") as handle:
                handle.write("HTTP " + str(err.code) + ": " + error_body)
            os.replace(tmp_path, error_path)

            if os.path.exists(path):
                os.remove(path)

            print("[HTTP ERROR]", req_id, err.code)

        except Exception as err:
            error_path = os.path.join(DATA_DIR, "error_" + req_id + ".txt")
            tmp_path = error_path + ".tmp"
            with open(tmp_path, "w", encoding="utf-8") as handle:
                handle.write(str(err))
            os.replace(tmp_path, error_path)

            if os.path.exists(path):
                os.remove(path)

            print("[ERROR]", req_id, err)

    time.sleep(0.15)
