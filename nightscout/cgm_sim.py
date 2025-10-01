#!/usr/bin/env python3
import os, time, json, hashlib, random, math
from datetime import datetime, timezone
import requests

# --- Config via env vars ---
NS_URL     = os.environ.get("NS_URL", "http://127.0.0.1")  # e.g., http://<ec2-ip> or https://ns.yourdomain.com
NS_TOKEN   = os.environ.get("NS_TOKEN")                    # admin token (preferred for writes)
API_SECRET = os.environ.get("API_SECRET")                  # fallback if you don't use a token
INTERVAL_S = int(os.environ.get("INTERVAL_S", "60"))       # seconds between points (CGM is ~300s, but 60 shows motion)
START_SGV  = int(os.environ.get("START_SGV", "110"))       # starting glucose mg/dL

# --- Helpers ---
def now_ms():
    return int(time.time() * 1000)

def iso_utc(ts=None):
    return datetime.fromtimestamp((ts or time.time()), tz=timezone.utc).replace(microsecond=0).isoformat().replace("+00:00", "Z")

def auth_for_requests():
    headers = {"Content-Type": "application/json"}
    url_entries = f"{NS_URL.rstrip('/')}/api/v1/entries"
    if NS_TOKEN:
        # token via query string
        url_entries += f"?token={NS_TOKEN}"
    elif API_SECRET:
        # legacy API-SECRET header expects SHA1 of the raw secret
        sha1 = hashlib.sha1(API_SECRET.encode("utf-8")).hexdigest()
        headers["API-SECRET"] = sha1
    else:
        raise SystemExit("Set NS_TOKEN (admin token) or API_SECRET to authorize writes.")
    return url_entries, headers

def direction_from_delta(dmg_per_min):
    # Basic mapping similar-ish to Nightscout UI thresholds
    if dmg_per_min >= 3:   return "DoubleUp"
    if dmg_per_min >= 2:   return "SingleUp"
    if dmg_per_min >= 1:   return "FortyFiveUp"
    if dmg_per_min <= -3:  return "DoubleDown"
    if dmg_per_min <= -2:  return "SingleDown"
    if dmg_per_min <= -1:  return "FortyFiveDown"
    return "Flat"

def simulate_next(prev, t):
    """
    Simple physiology-ish model:
    - baseline around 100–120 mg/dL
    - gentle random walk
    - occasional meal spikes and correction dips
    """
    # base drift (random walk)
    drift = random.uniform(-2.0, 2.0)

    # meal spike every ~15 min on average
    if random.random() < (1.0 / (15 * 60 / INTERVAL_S)):
        drift += random.uniform(20, 60)  # spike

    # correction/insulin event every ~25 min on average
    if random.random() < (1.0 / (25 * 60 / INTERVAL_S)):
        drift -= random.uniform(10, 35)  # dip

    # gentle pull towards baseline
    baseline = 110.0
    pull = (baseline - prev) * 0.03

    # noise
    noise = random.uniform(-1.0, 1.0)

    next_val = prev + drift + pull + noise
    # clamp into a plausible window
    return max(55.0, min(300.0, next_val))

def post_entry(url, headers, sgv, ts_ms, direction):
    payload = [{
        "type": "sgv",
        "sgv": int(round(sgv)),
        "date": ts_ms,
        "dateString": iso_utc(ts_ms/1000.0),
        "device": "python-sim",
        "direction": direction
    }]
    r = requests.post(url, headers=headers, data=json.dumps(payload), timeout=10)
    r.raise_for_status()
    return r

def main():
    url_entries, headers = auth_for_requests()
    print(f"Streaming CGM to: {url_entries}")
    print(f"Interval: {INTERVAL_S}s  Start: {START_SGV} mg/dL  (Ctrl+C to stop)\n")

    prev_sgv = float(START_SGV)
    prev_ts = now_ms()

    # Prime one point immediately
    try:
        post_entry(url_entries, headers, prev_sgv, prev_ts, "Flat")
        print(f"{iso_utc(prev_ts/1000.0)}  {int(prev_sgv)} mg/dL  Flat")
    except Exception as e:
        print("Initial post failed:", e)
        return

    while True:
        time.sleep(INTERVAL_S)
        ts = now_ms()
        sgv = simulate_next(prev_sgv, ts)
        # delta per minute
        minutes = max(1e-6, (ts - prev_ts) / 60000.0)
        dmg_per_min = (sgv - prev_sgv) / minutes
        dir_str = direction_from_delta(dmg_per_min)
        try:
            post_entry(url_entries, headers, sgv, ts, dir_str)
            print(f"{iso_utc(ts/1000.0)}  {int(round(sgv))} mg/dL  {dir_str}")
        except Exception as e:
            print("Post failed:", e)
        prev_sgv, prev_ts = sgv, ts

if __name__ == "__main__":
    main()
