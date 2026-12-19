"""Exercise an isolated acceptance clinic against a running E-FTR HTTPS service."""
import argparse
import base64
from contextlib import ExitStack
from datetime import datetime, timedelta, timezone
import json
import os
from pathlib import Path
import secrets
import ssl
from uuid import uuid4
from urllib.parse import urlsplit

import httpx


def require(condition, message):
    if not condition:
        raise RuntimeError(message)


def verify_message(sender, recipient, path, body):
    url = "/v1/message-updates"
    cursor = recipient.get(url).raise_for_status().json()["cursor"]
    sent = sender.post(path + "/messages", json={"body": body},
                       headers={"Idempotency-Key": str(uuid4())}).raise_for_status().json()
    update = recipient.get(url, params={"cursor": cursor}).raise_for_status().json()
    require(update["cursor"] != cursor, "Alıcı için canlı mesaj işareti değişmedi.")
    messages = recipient.get(path).raise_for_status().json()["messages"]
    require(any(row["id"] == sent["id"] and row["body"] == body for row in messages),
            "Gönderilen mesaj alıcının takip dosyasında bulunamadı.")

def verify_file(sender, recipient, path):
    cursor_path = "/v1/message-updates"
    cursor = recipient.get(cursor_path).raise_for_status().json()["cursor"]
    care_id = path.rsplit("/", 1)[-1]
    def summary():
        rows = recipient.get("/v1/relationships").raise_for_status().json()
        return next(row for row in rows if row["id"] == care_id)
    unread = summary()["unread"]
    content = b"%PDF-1.7\nKurmaca hasta raporu"
    file = sender.post(path + "/attachments", files={
        "file": ("Kurmaca-hasta-raporu.pdf", content, "application/pdf"),
    }).raise_for_status().json()
    update = recipient.get(cursor_path, params={"cursor": cursor}).raise_for_status().json()
    require(update["cursor"] != cursor, "Dosya yüklemesi canlı güncelleme işaretini değiştirmedi.")
    current = summary()
    require(current["unread"] == unread + 1 and current["last_message_kind"] == "file",
            "Dosya uzman bildirim sayısına eklenmedi.")
    detail = recipient.get(path).raise_for_status().json()
    require(any(row["attachment_id"] == file["id"] for row in detail["messages"]),
            "Dosya uzman konuşmasında görünmüyor.")
    require(recipient.get("/v1/attachments/" + file["id"]).raise_for_status().content == content,
            "Uzman yüklenen dosyayı indiremedi.")

def verify_program_cycle(expert, patient, path):
    updates = "/v1/message-updates"
    today = datetime.now(timezone.utc).date().isoformat()

    def cursor(client):
        return client.get(updates).raise_for_status().json()["cursor"]

    def changed(client, before):
        result = client.get(updates, params={"cursor": before}).raise_for_status().json()
        require(result["cursor"] != before, "Klinik güncelleme işareti değişmedi.")

    before = cursor(patient)
    program = expert.post(path + "/programs", json={
        "title": "Kurmaca kabul programı", "starts_on": today, "weekdays": list(range(1, 8)),
        "items": [{"name": "Kurmaca egzersiz", "sets": 2, "repetitions": 8}],
    }, headers={"Idempotency-Key": str(uuid4())}).raise_for_status().json()
    changed(patient, before)
    require(any(row["id"] == program["id"] for row in patient.get(path).raise_for_status().json()["programs"]),
            "Atanan program hasta takip alanında bulunamadı.")

    before = cursor(expert)
    feedback = patient.post("/v1/programs/" + program["id"] + "/completions", json={
        "scheduled_on": today, "program_revision": program["revision"],
        "item_id": program["items"][0]["id"], "state": "completed", "pain": 0,
        "note": "Kurmaca kabul geri bildirimi",
    }, headers={"Idempotency-Key": str(uuid4())}).raise_for_status().json()
    changed(expert, before)
    require(any(row["id"] == feedback["id"] and row["pain"] == 0
                for row in expert.get(path).raise_for_status().json()["completions"]),
            "Sıfır ağrı değeri uzman takip alanına ulaşmadı.")

    metric = expert.post(path + "/metrics", json={
        "name": "Kurmaca kabul ölçütü", "unit": "°",
    }).raise_for_status().json()
    before = cursor(patient)
    visit = expert.post(path + "/assessments", json={
        "occurred_at": (datetime.now(timezone.utc) - timedelta(seconds=2)).isoformat(),
        "values": [{"metric_id": metric["id"], "value": 0, "method": "Kurmaca ölçüm"}],
        "shared_note": "Kurmaca paylaşılan kayıt", "private_note": "Kurmaca uzman notu",
    }, headers={"Idempotency-Key": str(uuid4())}).raise_for_status().json()
    changed(patient, before)
    visible = next(row for row in patient.get(path).raise_for_status().json()["assessments"]
                   if row["id"] == visit["id"])
    require(visible["values"][0]["value"] == 0 and "private_note" not in visible,
            "Paylaşılan muayene veya uzman notu erişim sınırı hatalı.")


def acceptance_context(url, invite, ca_file):
    endpoint = urlsplit(url)
    require(endpoint.scheme == "https" and endpoint.hostname and endpoint.username is None
            and endpoint.password is None and endpoint.path in ("", "/")
            and not endpoint.query and not endpoint.fragment, "Kök HTTPS adresi gerekli.")
    email = invite["expert_email"]
    require(email.startswith("eftr-kabul-") and email.endswith("@example.com"),
            "Kurmaca kabul kliniği için eftr-kabul- ile başlayan example.com daveti gerekli.")
    return ssl.create_default_context(cafile=ca_file)


def prepare_device_fixtures(url, invite, ca_file, directory):
    require((urlsplit(url).hostname == "127.0.0.1") == (ca_file is not None),
            "Yerel cihaz testi geçici sertifikayla, uzak test normal HTTPS ile çalışır.")
    context = acceptance_context(url, invite, ca_file)
    expert_path, patient_path = directory / "expert.json", directory / "patient.json"
    require(not expert_path.exists() and not patient_path.exists(), "Cihaz dosyaları zaten var.")
    password = secrets.token_urlsafe(32)
    with httpx.Client(base_url=url, verify=context, timeout=30) as client:
        session = client.post("/v1/auth/activate", json={
            "name": "Kurmaca Cihaz Uzmanı", "email": invite["expert_email"],
            "password": password, "invitation": invite["invitation"],
        }).raise_for_status().json()
        client.post("/v1/auth/logout", headers={
            "Authorization": "Bearer " + session["token"],
        }).raise_for_status()
    shared = {
        "API_BASE_URL": url, "FTR_CLINIC_RELEASE": "true",
        "CLINIC_TEST_CA": base64.b64encode(ca_file.read_bytes()).decode() if ca_file else "",
    }
    for path, values in (
        (expert_path, {**shared, "CLINIC_TEST_ROLE": "expert",
                       "CLINIC_TEST_EMAIL": invite["expert_email"], "CLINIC_TEST_PASSWORD": password}),
        (patient_path, {**shared, "CLINIC_TEST_ROLE": "patient",
                        "CLINIC_TEST_EMAIL": f"eftr-hasta-{uuid4().hex}@example.com",
                        "CLINIC_TEST_PASSWORD": secrets.token_urlsafe(32),
                        "CLINIC_TEST_JOIN_CODE": invite["join_code"]}),
    ):
        descriptor = os.open(path, os.O_CREAT | os.O_EXCL | os.O_WRONLY, 0o600)
        with os.fdopen(descriptor, "w", encoding="utf-8") as output:
            json.dump(values, output)


def push_acceptance(url, invite, ca_file, directory, *, prepare, file_push=False):
    require((urlsplit(url).hostname == "127.0.0.1") == (ca_file is not None),
            "Yerel bildirim testi geçici sertifikayla, uzak test normal HTTPS ile çalışır.")
    context = acceptance_context(url, invite, ca_file)
    expert = json.loads((directory / "expert.json").read_text(encoding="utf-8"))
    patient = json.loads((directory / "patient.json").read_text(encoding="utf-8"))
    require(expert["CLINIC_TEST_EMAIL"] == invite["expert_email"]
            and patient["CLINIC_TEST_EMAIL"].startswith("eftr-hasta-")
            and patient["CLINIC_TEST_EMAIL"].endswith("@example.com"),
            "Yalnız kurmaca bildirim kayıtları kullanılabilir.")
    with ExitStack() as stack:
        def account(config, route, **fields):
            client = stack.enter_context(httpx.Client(base_url=url, verify=context, timeout=30))
            session = client.post("/v1/auth/" + route, json={
                "email": config["CLINIC_TEST_EMAIL"],
                "password": config["CLINIC_TEST_PASSWORD"], **fields,
            }).raise_for_status().json()
            client.headers["Authorization"] = "Bearer " + session["token"]
            stack.callback(lambda: client.post("/v1/auth/logout").raise_for_status())
            return client

        expert_client = account(expert, "login")
        if prepare:
            patient_client = account(patient, "register", name="Kurmaca Bildirim Hastası")
            care = patient_client.post("/v1/relationships/join", json={
                "code": invite["join_code"],
            }).raise_for_status().json()
            require(care["status"] == "pending" and care["clinic_id"] == invite["clinic_id"],
                    "Kurmaca hasta doğru klinikte beklemiyor.")
            expert_client.post("/v1/relationships/" + care["id"] + "/decision",
                               json={"decision": "approved"}).raise_for_status()
            return
        relationships = expert_client.get("/v1/relationships").raise_for_status().json()
        require(len(relationships) == 1 and relationships[0]["status"] == "approved"
                and relationships[0]["clinic_id"] == invite["clinic_id"],
                "Tek onaylı kurmaca hasta bekleniyor.")
        path = "/v1/relationships/" + relationships[0]["id"]
        if file_push:
            expert_client.post(path + "/attachments", files={
                "file": ("Kurmaca-bildirim.pdf", b"%PDF-1.7\nKurmaca bildirim", "application/pdf"),
            }).raise_for_status()
        else:
            expert_client.post(path + "/messages", json={"body": "Kurmaca Firebase arka plan mesajı"},
                               headers={"Idempotency-Key": str(uuid4())}).raise_for_status()


def run_acceptance(url, invite, ca_file):
    email = invite["expert_email"]
    context = acceptance_context(url, invite, ca_file)
    with ExitStack() as stack:
        def account(route, details):
            client = stack.enter_context(httpx.Client(base_url=url, verify=context, timeout=30))
            session = client.post("/v1/auth/" + route, json={
                **details, "password": secrets.token_urlsafe(32),
            }).raise_for_status().json()
            client.headers["Authorization"] = "Bearer " + session["token"]
            stack.callback(lambda: client.post("/v1/auth/logout").raise_for_status())
            return client

        expert = account("activate", {"name": "Kurmaca Fizyoterapist", "email": email,
                                       "invitation": invite["invitation"]})
        patient = account("register", {"name": "Kurmaca Hasta",
                                        "email": f"eftr-hasta-{uuid4().hex}@example.com"})
        care = patient.post("/v1/relationships/join", json={
            "code": invite["join_code"],
        }).raise_for_status().json()
        require(care["status"] == "pending" and care["clinic_id"] == invite["clinic_id"],
                "Katılım isteği beklenen klinikte beklemiyor.")
        path = "/v1/relationships/" + care["id"]
        require(patient.get(path).status_code == 403, "Onay öncesi takip erişimi beklenmedik.")
        requests = expert.get("/v1/relationships").raise_for_status().json()
        require(any(row["id"] == care["id"] and row["status"] == "pending" for row in requests),
                "Uzman bekleyen isteği göremedi.")
        expert.post(path + "/decision", json={"decision": "approved"}).raise_for_status()
        require(patient.get(path).raise_for_status().json()["status"] == "approved",
                "Uzman onayı hasta oturumuna ulaşmadı.")
        verify_message(patient, expert, path, "Kurmaca hastadan kabul testi mesajı")
        verify_file(patient, expert, path)
        verify_message(expert, patient, path, "Kurmaca fizyoterapistten kabul testi yanıtı")
        verify_program_cycle(expert, patient, path)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--url", required=True)
    parser.add_argument("--invite", required=True, type=Path)
    parser.add_argument("--ca-file", type=Path)
    mode = parser.add_mutually_exclusive_group()
    mode.add_argument("--device-fixtures", type=Path)
    mode.add_argument("--prepare-push", type=Path)
    mode.add_argument("--send-push", type=Path)
    parser.add_argument("--file-push", action="store_true")
    args = parser.parse_args()
    invite = json.loads(args.invite.read_text(encoding="utf-8"))
    if args.device_fixtures:
        prepare_device_fixtures(args.url, invite, args.ca_file, args.device_fixtures)
        print("Kurmaca cihaz testine ait yerel giriş dosyaları hazır.")
    elif args.prepare_push or args.send_push:
        push_acceptance(url=args.url, invite=invite, ca_file=args.ca_file,
                        directory=args.prepare_push or args.send_push,
                        prepare=args.prepare_push is not None, file_push=args.file_push)
        print("Kurmaca bildirim kabul işlemi tamamlandı.")
    else:
        run_acceptance(args.url, invite, args.ca_file)
        print("HTTPS üzerinden katılım, onay, mesaj, dosya, egzersiz, geri bildirim ve muayene teslimi doğrulandı.")
