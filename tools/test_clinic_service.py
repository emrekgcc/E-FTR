"""Exercise an isolated acceptance clinic against a running E-FTR HTTPS service."""
import argparse
from contextlib import ExitStack
import json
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


def run_acceptance(url, invite, ca_file):
    endpoint = urlsplit(url)
    require(endpoint.scheme == "https" and endpoint.hostname and endpoint.username is None
            and endpoint.password is None and endpoint.path in ("", "/")
            and not endpoint.query and not endpoint.fragment, "Kök HTTPS adresi gerekli.")
    email = invite["expert_email"]
    require(email.startswith("eftr-kabul-") and email.endswith("@example.com"),
            "Kurmaca kabul kliniği için eftr-kabul- ile başlayan example.com daveti gerekli.")
    context = ssl.create_default_context(cafile=ca_file)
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
        verify_message(expert, patient, path, "Kurmaca fizyoterapistten kabul testi yanıtı")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--url", required=True)
    parser.add_argument("--invite", required=True, type=Path)
    parser.add_argument("--ca-file", type=Path)
    args = parser.parse_args()
    run_acceptance(args.url, json.loads(args.invite.read_text(encoding="utf-8")), args.ca_file)
    print("HTTPS üzerinden hasta katılımı, uzman onayı ve iki yönlü mesaj teslimi doğrulandı.")
