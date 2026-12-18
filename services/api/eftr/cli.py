import argparse
import json
import os
import secrets
from datetime import datetime, timedelta, timezone
from pathlib import Path

from sqlalchemy import select

from . import models as m
from .database import create_database
from .deployment import production_mode, require_postgres
from .schema import prepare_schema, upgrade_schema
from .security import digest, expires, passwords


def create_clinic(db, name, specialty, email):
    code = secrets.token_hex(5).upper()
    invitation = secrets.token_urlsafe(32)
    clinic = m.Clinic(name=name, specialty=specialty, invite_hash=digest(code))
    db.add(clinic)
    db.flush()
    db.add(m.ExpertInvitation(token_hash=digest(invitation), clinic_id=clinic.id,
                             email=email.lower(), expires_at=expires(72)))
    return {"clinic_id": clinic.id, "join_code": code, "invitation": invitation, "expert_email": email}


def seed(db):
    if db.scalar(select(m.User.id).limit(1)):
        raise SystemExit("Örnek kurulum yalnızca boş veritabanında çalıştırılabilir.")
    result = {"notice": "Tamamı örnek kayıtlardır. Gerçek sağlık verisi içermez."}
    users = []
    for name, email, role in [("Selin Örnek", "uzman@example.com", "expert"),
                               ("Deniz Örnek", "hasta@example.com", "patient"),
                               ("Ece Örnek", "bekleyen@example.com", "patient"),
                               ("Arda Örnek", "diyetisyen@example.com", "expert")]:
        password = secrets.token_urlsafe(18)
        user = m.User(name=name, email=email, role=role, password_hash=passwords.hash(password))
        db.add(user)
        db.flush()
        result[role + "_" + str(len(users))] = {"email": email, "password": password}
        users.append(user)
    expert, patient, pending, dietitian = users
    clinic_data = create_clinic(db, "Denge Fizyoterapi · Örnek", "physiotherapy", expert.email)
    clinic = db.get(m.Clinic, clinic_data["clinic_id"])
    clinic.owner_id = expert.id
    diet_data = create_clinic(db, "Rota Beslenme · Örnek", "nutrition", dietitian.email)
    db.get(m.Clinic, diet_data["clinic_id"]).owner_id = dietitian.id
    result["physiotherapy_join_code"] = clinic_data["join_code"]
    result["nutrition_join_code"] = diet_data["join_code"]
    # Kullanılmayan aktivasyon davetlerini örnek kurulumda tutma.
    for invite in db.scalars(select(m.ExpertInvitation)).all():
        invite.used = True
    care = m.CareRelationship(patient_id=patient.id, expert_id=expert.id, clinic_id=clinic.id, status="approved")
    db.add(care)
    db.add(m.CareRelationship(patient_id=pending.id, expert_id=expert.id, clinic_id=clinic.id))
    db.add(m.CareRelationship(patient_id=patient.id, expert_id=dietitian.id, clinic_id=diet_data["clinic_id"], status="approved"))
    db.flush()
    metric = m.MetricDefinition(clinic_id=clinic.id, name="Boyun sağ rotasyonu", unit="°", body_area="Boyun", side="right", minimum=0)
    pain = m.MetricDefinition(clinic_id=clinic.id, name="Hareket sırasında ağrı", unit="/10", body_area="Boyun", minimum=0, maximum=10)
    db.add_all([metric, pain])
    db.flush()
    now = datetime.now(timezone.utc)
    for days, angle, score in [(21, 35, 6), (14, 42, 4), (7, None, 3), (1, 52, 0)]:
        db.add(m.Assessment(relationship_id=care.id, expert_id=expert.id,
            occurred_at=(now - timedelta(days=days)).isoformat(),
            values=[{"metric_id": metric.id, "value": angle, "method": "Gonyometre", "device": ""},
                    {"metric_id": pain.id, "value": score, "method": "Hasta bildirimi", "device": ""}],
            shared_note="Örnek takip kaydı.", private_note="Yalnızca uzman ekranına ait örnek not."))
    exercise = m.Exercise(name="Omuz çevresi hareketi · Örnek", description="Tanıtım içeriği. Klinik kullanım için uzman tarafından düzenlenmelidir.", source="E-FTR örnek kütüphanesi")
    db.add(exercise)
    item = {"id": m.identifier(), "name": "Kişiye özel hareket · Örnek", "description": "Uzmanın hasta için hazırlayacağı açıklama burada yer alır. Bu örnek bir tedavi önerisi değildir.", "sets": 2, "repetitions": 8, "duration_seconds": None, "note": "Örnek görev"}
    program = m.Program(relationship_id=care.id, title="Ev programı · Örnek", starts_on=(now - timedelta(days=7)).date().isoformat(), ends_on=(now + timedelta(days=21)).date().isoformat(), weekdays=list(range(1, 8)), items=[item], note="Yalnızca ürün akışını göstermek için hazırlanmıştır.")
    db.add(program)
    db.flush()
    from .records import program as serialize_program
    db.add(m.ProgramRevision(program_id=program.id, revision=1, content=serialize_program(program)))
    db.add(m.Message(relationship_id=care.id, sender_id=expert.id, body="Merhaba Deniz, bu alan bakım ekibinle güvenli iletişim akışını gösteren örnek görüşmedir."))
    return result


def main():
    parser = argparse.ArgumentParser(description="E-FTR kurulum aracı")
    sub = parser.add_subparsers(dest="command", required=True)
    sub.add_parser("migrate", help="PostgreSQL şemasını bu E-FTR sürümüne yükselt")
    backup = sub.add_parser("backup", help="PostgreSQL kayıtlarını ve dosyalarını yedekle")
    backup.add_argument("--output", type=Path, required=True)
    restore = sub.add_parser("restore", help="Yedeği ayrı bir boş PostgreSQL veritabanına aç")
    restore.add_argument("--input", type=Path, required=True)
    demo = sub.add_parser("seed-demo")
    demo.add_argument("--output", default="../../.local/demo-accounts.json")
    scenarios = sub.add_parser("seed-scenarios")
    scenarios.add_argument("--output", required=True)
    clinic = sub.add_parser("create-clinic")
    clinic.add_argument("--name", required=True)
    clinic.add_argument("--specialty", choices=["physiotherapy", "nutrition"], required=True)
    clinic.add_argument("--email", required=True)
    clinic.add_argument("--output", required=True)
    args = parser.parse_args()
    if production_mode():
        if args.command in ("seed-demo", "seed-scenarios"):
            raise SystemExit("Üretim modunda örnek veri kurulumu kapalı.")
        if args.command == "create-clinic" and args.specialty != "physiotherapy":
            raise SystemExit("E-FTR üretim modunda yalnız FTR kliniği açılır.")
        require_postgres()
    if args.command in ("backup", "restore"):
        from .backup import BackupError, backup_database, restore_database

        if not os.environ.get("EFTR_DATABASE_URL") or not os.environ.get("EFTR_DATA_DIR"):
            raise SystemExit("EFTR_DATABASE_URL ve EFTR_DATA_DIR açıkça tanımlanmalı.")
        engine, _ = create_database()
        if engine.dialect.name != "postgresql":
            raise SystemExit("Yedekleme ve geri yükleme için PostgreSQL gerekli.")
        data_directory = Path(os.environ["EFTR_DATA_DIR"]).resolve()
        try:
            if args.command == "backup":
                backup_database(engine, data_directory, args.output.resolve())
                print("Yedek tamamlandı.")
            else:
                restore_database(engine, data_directory, args.input.resolve())
                print("Geri yükleme tamamlandı.")
        except (BackupError, OSError) as error:
            message = str(error) if isinstance(error, BackupError) else "Yedek dosyaları okunamadı veya yazılamadı."
            raise SystemExit(message) from None
        finally:
            engine.dispose()
        return
    engine, sessions = create_database()
    if args.command == "migrate":
        if engine.dialect.name != "postgresql":
            raise SystemExit("Göç için EFTR_DATABASE_URL bir PostgreSQL bağlantısını göstermeli.")
        upgrade_schema(engine)
        print("PostgreSQL şeması güncel.")
        return
    prepare_schema(engine)
    target = Path(args.output).resolve()
    target.parent.mkdir(mode=0o700, parents=True, exist_ok=True)
    if target.exists():
        raise SystemExit("Çıktı dosyası zaten var; üzerine yazılmadı.")
    with sessions() as db:
        if args.command == "seed-scenarios":
            from .scenarios import seed_scenarios
            result = seed_scenarios(db)
        elif args.command == "seed-demo":
            result = seed(db)
        else:
            result = create_clinic(db, args.name, args.specialty, args.email)
        # Kimlik bilgileri konsola veya Git'e yazılmaz.
        descriptor = os.open(target, os.O_CREAT | os.O_EXCL | os.O_WRONLY, 0o600)
        try:
            with os.fdopen(descriptor, "w", encoding="utf-8") as output:
                json.dump(result, output, ensure_ascii=False, indent=2)
            db.commit()
        except Exception:
            target.unlink(missing_ok=True)
            raise
    print("Kurulum tamamlandı. Yerel erişim bilgileri belirtilen çıktı dosyasına yazıldı.")


if __name__ == "__main__":
    main()
