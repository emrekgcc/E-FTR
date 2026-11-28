"""Yalnızca ayrı bir yerel örnek veritabanına kurulabilen kurgusal vakalar."""
import secrets
from datetime import datetime, timedelta, timezone

from sqlalchemy import select

from . import models as m
from .records import program as serialize_program
from .security import digest, passwords

DATASET = "clinical-workbench-v2"


def seed_scenarios(db):
    if db.scalar(select(m.User.id).limit(1)):
        raise SystemExit("Senaryolar yalnızca boş bir örnek veritabanına kurulabilir.")
    now = datetime.now(timezone.utc).replace(hour=9, minute=0, second=0, microsecond=0)

    def at(days, hour=9):
        return (now - timedelta(days=days)).replace(hour=hour).isoformat()

    def day(days):
        return (now - timedelta(days=days)).date().isoformat()

    credentials = {}

    def user(key, name, role, avatar="sun", height=None):
        password = secrets.token_urlsafe(24)
        person = m.User(name=name, email=f"{key}@example.com", role=role,
                        password_hash=passwords.hash(password), avatar=avatar, height_cm=height)
        db.add(person)
        db.flush()
        credentials[key] = {"name": name, "email": person.email, "password": password}
        return person

    physio = user("selin", "Selin Aydın", "expert")
    dietitian = user("arda", "Arda Ergin", "expert")
    deniz = user("deniz", "Deniz Yılmaz", "patient", "wave", 172)
    mert = user("mert", "Mert Kaya", "patient", "mountain", 181)
    elif_patient = user("elif", "Elif Demir", "patient", "sun", 165)
    pending = user("ece", "Ece Aksoy", "patient", "leaf", 168)
    codes = {}

    def clinic(name, specialty, owner):
        code = secrets.token_hex(5).upper()
        row = m.Clinic(name=name, specialty=specialty, owner_id=owner.id, invite_hash=digest(code))
        db.add(row)
        db.flush()
        codes[specialty] = code
        return row

    ftr = clinic("Denge Fizyoterapi", "physiotherapy", physio)
    nutrition = clinic("Rota Beslenme", "nutrition", dietitian)

    def care(patient, expert, location, status="approved"):
        row = m.CareRelationship(patient_id=patient.id, expert_id=expert.id,
                                clinic_id=location.id, status=status, requested_at=at(35))
        db.add(row)
        db.flush()
        return row

    deniz_ftr = care(deniz, physio, ftr)
    mert_ftr = care(mert, physio, ftr)
    elif_nutrition = care(elif_patient, dietitian, nutrition)
    deniz_nutrition = care(deniz, dietitian, nutrition)
    care(pending, physio, ftr, "pending")

    def metric(location, name, unit, body_area="", side="none", minimum=0, maximum=None):
        row = m.MetricDefinition(clinic_id=location.id, name=name, unit=unit,
                                 body_area=body_area, side=side, minimum=minimum, maximum=maximum)
        db.add(row)
        db.flush()
        return row

    rotation = metric(ftr, "Boyun sağ rotasyonu", "°", "Boyun", "right", maximum=90)
    pain = metric(ftr, "Hareket sırasında ağrı", "/10", "Boyun", maximum=10)
    flexion = metric(ftr, "Boyun fleksiyonu", "°", "Boyun", maximum=60)
    weight = metric(nutrition, "Vücut ağırlığı", "kg", maximum=250)
    fat = metric(nutrition, "Yağ oranı", "%", maximum=100)
    muscle = metric(nutrition, "Kas kütlesi", "kg", maximum=100)
    waist = metric(nutrition, "Bel çevresi", "cm", "Bel", maximum=200)

    def visit(relationship, expert, days, readings, diagnosis, shared, private):
        db.add(m.Assessment(relationship_id=relationship.id, expert_id=expert.id,
            occurred_at=at(days), created_at=at(days), diagnosis=diagnosis,
            values=[{"metric_id": definition.id, "value": value, "method": method, "device": device}
                    for definition, value, method, device in readings],
            shared_note=shared, private_note=private))

    ftr_notes = [
        "İlk değerlendirme. Masa başında geçen süre ve gün içindeki yakınmalar kaydedildi.",
        "Hasta sabah tutukluğunun daha kısa sürdüğünü bildirdi. Hareketler birlikte gözden geçirildi.",
        "Uzun çalışma günü sonrasında yakınma bildirdi. Ev programı uygulama sırası tekrar gösterildi.",
        "Sağ rotasyon bu görüşmede ölçülemedi. Önceki değer kopyalanmadı; kayıt boş bırakıldı.",
        "Hasta programı çoğu gün tamamladığını bildirdi. İkinci program sürümü kaydedildi.",
        "Günlük takip ve son geri bildirimler değerlendirildi. Bir sonraki kontrolde aynı yöntem kullanılacak.",
    ]
    for index, (days, angle, score, bend) in enumerate([
        (35, 34, 7, 28), (28, 39, 6, 31), (21, 43, 5, 34),
        (14, None, 4, 37), (7, 51, 2, 41), (1, 57, 0, 44),
    ]):
        visit(deniz_ftr, physio, days,
              [(rotation, angle, "Gonyometre", "Klinik gonyometresi"),
               (pain, score, "Hasta bildirimi", ""),
               (flexion, bend, "Gonyometre", "Klinik gonyometresi")],
              "Mekanik boyun ağrısı", ftr_notes[index],
              "Örnek uzman notu: görüşme sırasında belirtilen iş yükü ve uygulama tekniği yeniden değerlendirilecek.")
    for days, angle, score in [(21, 42, 5), (10, 46, 4), (2, 49, 3)]:
        visit(mert_ftr, physio, days,
              [(rotation, angle, "Gonyometre", "Klinik gonyometresi"), (pain, score, "Hasta bildirimi", "")],
              "Boyun hareket kısıtlılığı", "Çalışma molaları ve ev programı uygulaması görüşüldü.",
              "Örnek uzman notu: bir sonraki görüşmede oturma düzeni yeniden sorulacak.")

    nutrition_notes = [
        "İlk görüşme. Öğün düzeni, çalışma saatleri ve mevcut alışkanlıklar kaydedildi.",
        "Öğle öğününün iş günlerinde atlandığı bildirildi. Günlük kayıtlar birlikte incelendi.",
        "Vardiya değişikliği konuşuldu. Programın ikinci sürümünde görev saatleri güncellendi.",
        "Bu görüşmede cihaz ölçümü yapılmadı. Yağ oranı ve kas kütlesi boş bırakıldı.",
        "Son iki haftanın kayıtları değerlendirildi. Güncel program ve ölçüm yöntemi korundu.",
    ]
    for index, (days, kg, body_fat, lean, cm) in enumerate([
        (35, 79.8, 34.2, 45.1, 92), (28, 79.1, 33.8, 45.3, 91),
        (21, 78.6, 33.2, 45.4, 90), (14, 78.0, None, None, 89.5),
        (1, 77.2, 32.1, 45.7, 88),
    ]):
        visit(elif_nutrition, dietitian, days,
              [(weight, kg, "Klinik tartısı", "Tartı A"),
               (fat, body_fat, "Biyoempedans", "BIA A"),
               (muscle, lean, "Biyoempedans", "BIA A"),
               (waist, cm, "Mezura", "Klinik mezurası")],
              "Beslenme alışkanlıklarının takibi", nutrition_notes[index],
              "Örnek uzman notu: vardiya saatleriyle öğün kaydı arasındaki ilişki sonraki görüşmede değerlendirilecek.")
    for days, kg in [(20, 72.4), (9, 72.0), (2, 71.8)]:
        visit(deniz_nutrition, dietitian, days,
              [(weight, kg, "Klinik tartısı", "Tartı A"), (waist, 84 if days == 20 else 83, "Mezura", "Klinik mezurası")],
              "Öğün düzeni takibi", "Öğün saatleri ve günlük kayıt alışkanlığı görüşüldü.",
              "Örnek beslenme notu; fizyoterapi kliniğine gönderilmez.")

    def item(name, description, **fields):
        return {"id": m.identifier(), "name": name, "description": description,
                "sets": None, "repetitions": None, "duration_seconds": None,
                "note": "", **fields}

    def program(relationship, title, kind, items, revision=1, old_items=None):
        row = m.Program(relationship_id=relationship.id, title=title, kind=kind,
            starts_on=day(28), ends_on=day(-28), weekdays=list(range(1, 8)),
            items=items, revision=revision, created_at=at(28),
            note="Bu kurgusal program yalnızca uygulamanın işleyişini göstermek içindir.")
        db.add(row)
        db.flush()
        if old_items:
            old = {**serialize_program(row), "revision": 1, "items": old_items}
            db.add(m.ProgramRevision(program_id=row.id, revision=1, content=old, changed_at=at(28)))
        db.add(m.ProgramRevision(program_id=row.id, revision=revision,
                                 content=serialize_program(row), changed_at=at(7 if revision > 1 else 28)))
        return row

    neck = item("Boyun rotasyon çalışması", "Görüşmede gösterilen hareketin uygulama kaydı.", sets=2, repetitions=8, note="Uzmanın muayenede belirlediği sınırlar esas alınır.")
    from .exercise_catalog import builtin_exercises
    resource = builtin_exercises()['eftr-neck-rotation']
    neck.update(exercise_id=resource['id'], video_url=resource['video_url'], diagram_key=resource['diagram_key'], source_url=resource['source_url'])
    shoulder = item("Skapula kontrolü", "Görüşmede gösterilen kontrol çalışmasının kaydı.", sets=2, repetitions=10)
    pause = item("Masa başı mola kaydı", "Gün içindeki çalışma molalarını not edin.", duration_seconds=60)
    previous_neck = {**neck, "name": "Boyun rotasyonu · başlangıç", "sets": 1, "repetitions": 6}
    deniz_program = program(deniz_ftr, "Boyun hareket ve kontrol programı", "exercise",
                            [neck, shoulder, pause], 2, [previous_neck, shoulder, pause])
    mert_item = item("Boyun hareket kaydı", "Görüşmede gösterilen çalışmanın uygulama kaydı.", sets=1, repetitions=6)
    mert_program = program(mert_ftr, "Evde hareket takibi", "exercise", [mert_item])
    breakfast = item("Kahvaltı kaydı", "Öğün içeriğini ve saatini günlüğe not edin.", note="İş günü ve izin günü ayrı değerlendirilecek.")
    lunch = item("Öğle öğünü kaydı", "Öğün düzeni için günün kaydını tamamlayın.", note="Vardiya saatine göre görüşmede planlanan aralık.")
    water = item("Günlük sıvı kaydı", "Gün içindeki sıvı tüketiminizi not edin.")
    elif_program = program(elif_nutrition, "Vardiya düzenine uygun öğün takibi", "nutrition",
                           [breakfast, lunch, water], 2,
                           [breakfast, {**lunch, "note": "İlk görüşmedeki çalışma saatleri."}, water])
    deniz_meal = item("Öğün günlüğü", "Öğün saatlerini ve gün içindeki notlarınızı kaydedin.")
    deniz_meal_program = program(deniz_nutrition, "Öğün düzeni günlüğü", "nutrition", [deniz_meal])

    def feedback(relationship, row, items, count, exercise=False):
        for days in range(count, 0, -1):
            if days in {4, 11, 19}:
                continue
            revision = 1 if row.revision == 2 and days > 7 else row.revision
            for index, task in enumerate(items):
                state = "unable" if days == 18 and index == 0 else "partial" if (days + index) % 7 == 0 else "completed"
                score = max(0, min(6, (days - 1) // 4)) if exercise and index == 0 else None
                note = "Yoğun iş günü nedeniyle kısmen tamamladım." if state == "partial" else "O gün uygulayamadım; not bıraktım." if state == "unable" else ""
                db.add(m.Completion(relationship_id=relationship.id, program_id=row.id,
                    scheduled_on=day(days), item_id=task["id"], program_revision=revision,
                    state=state, pain=score, body_area="Boyun" if score is not None else "",
                    note=note, updated_at=at(days, 17)))

    feedback(deniz_ftr, deniz_program, [neck, shoulder, pause], 27, True)
    feedback(mert_ftr, mert_program, [mert_item], 14, True)
    feedback(elif_nutrition, elif_program, [breakfast, lunch, water], 27)
    feedback(deniz_nutrition, deniz_meal_program, [deniz_meal], 18)
    db.add_all([
        m.Exercise(clinic_id=ftr.id, name="Boyun rotasyon kaydı", description="Uzmanın gösterdiği çalışmanın genel içerik kaydı.", source="Klinik kütüphanesi"),
        m.Exercise(clinic_id=ftr.id, name="Skapula kontrolü", description="Muayenede değerlendirilen çalışmanın kütüphane kaydı.", source="Klinik kütüphanesi"),
    ])

    def conversation(relationship, expert, patient, entries):
        for days, hour, by_patient, text in entries:
            db.add(m.Message(relationship_id=relationship.id,
                sender_id=patient.id if by_patient else expert.id, body=text, created_at=at(days, hour)))
        relationship.patient_seen_at = at(2, 18)
        relationship.expert_seen_at = at(2, 18)

    conversation(deniz_ftr, physio, deniz, [
        (21, 10, False, "Deniz merhaba, uygulama kayıtlarını bu alandan takip edebiliriz. Görüşmede gösterdiğimiz programı ekledim."),
        (20, 16, True, "Merhaba, akşam çalışmasını işten geldikten sonra kaydettim. İkinci sette biraz zorlandım."),
        (19, 11, False, "Notunu gördüm. Bir sonraki görüşmede uygulama tekniğini birlikte tekrar gözden geçirelim."),
        (7, 12, False, "Bugünkü görüşmemizden sonra programın ikinci sürümünü kaydettim. Önceki kayıtların geçmişte duruyor."),
        (1, 17, True, "Bugünkü çalışmayı tamamladım, ağrı için 0 girdim. Sonraki kontrolde çalışma masasının fotoğrafını da paylaşacağım."),
    ])
    conversation(elif_nutrition, dietitian, elif_patient, [
        (28, 11, False, "Elif merhaba, ilk haftanın kayıtlarını buradan görebiliyorum. Öğün saatlerini not etmen görüşmemizde yardımcı olacak."),
        (22, 17, True, "Bu hafta vardiyam değişti, öğle öğünü birkaç gün gecikti. Not alanına ekledim."),
        (21, 12, False, "Görüşmede konuştuğumuz saatleri programda güncelledim. Kayıtlarını yeni program üzerinden sürdürebilirsin."),
        (1, 16, True, "Bu haftanın kayıtlarını tamamladım. İzin günlerinde saatler değişiyor, onları da not ettim."),
    ])
    conversation(mert_ftr, physio, mert, [(2, 16, True, "Bugünkü kayda çalışma sonrası notumu ekledim.")])
    conversation(deniz_nutrition, dietitian, deniz, [(2, 14, False, "Öğün günlüğünü bu takip alanına ekledim. Bir sonraki görüşmede kayıtları birlikte inceleyeceğiz.")])
    seed_meal_plan(db, elif_nutrition, nutrition, dietitian, now)
    return {
        "dataset": DATASET,
        "notice": "Bütün kişiler, ölçümler, programlar ve görüşmeler kurgusaldır. Tedavi önerisi değildir.",
        "join_codes": codes,
        "scenarios": [
            {"title": "Fizyoterapi", "summary": "Deniz Yılmaz · 6 muayene · 2 program sürümü · 4 haftalık geri bildirim",
             "accounts": [{**credentials["selin"], "role": "Fizyoterapist"}, {**credentials["deniz"], "role": "Hasta"}]},
            {"title": "Beslenme takibi", "summary": "Elif Demir · 5 görüşme · 7 günlük öğün planı · 4 ölçüt",
             "accounts": [{**credentials["arda"], "role": "Diyetisyen"}, {**credentials["elif"], "role": "Hasta"}]},
        ],
        "other_accounts": [credentials["mert"], credentials["ece"]],
    }


def seed_meal_plan(db, care, clinic, expert, now):
    from .nutrition import estimate_energy, food_catalog, serialize_plan, snapshot_days
    from .nutrition_schemas import EnergyInput, NutritionDayInput
    catalog = food_catalog()[1]
    # Aynı USDA kaynak satırları uygulamanın kütüphanesinde de bulunur.
    menu = [
        ('breakfast', 'usda-173424', 100), ('breakfast', 'usda-172688', 60),
        ('breakfast', 'usda-168409', 100), ('morning_snack', 'usda-171688', 150),
        ('morning_snack', 'usda-170567', 20), ('lunch', 'usda-171477', 120),
        ('lunch', 'usda-170287', 180), ('lunch', 'usda-171413', 10),
        ('afternoon_snack', 'usda-173944', 120), ('afternoon_snack', 'usda-171265', 200),
        ('dinner', 'usda-172421', 200), ('dinner', 'usda-168463', 150),
        ('dinner', 'usda-171284', 150), ('dinner', 'usda-172688', 50),
        ('evening_snack', 'usda-170187', 20),
    ]
    ingredients = [('usda-171284', 150), ('usda-169705', 50), ('usda-173944', 100)]
    nutrients = {}
    for field in ('kcal', 'protein_g', 'carbohydrate_g', 'fat_g', 'fiber_g'):
        values = [catalog[identifier]['nutrients'][field] for identifier, _ in ingredients]
        nutrients[field] = None if any(value is None for value in values) else round(sum(catalog[identifier]['nutrients'][field] * grams / 100 for identifier, grams in ingredients) / 3, 5)
    recipe = m.ClinicFood(clinic_id=clinic.id, author_id=expert.id, name='Yoğurtlu yulaf kasesi · örnek tarif', category='Özel ürün ve tarifler',
        nutrients=nutrients, yield_grams=300, energy_method='recipe_ingredients',
        recipe='150 g sade tam yağlı yoğurt, 50 g yulaf ve 100 g muzu birleştirin. Örnek tarifin 300 g toplam ağırlığı üzerinden USDA içerik değerleriyle hesaplanmıştır. Kişisel beslenme önerisi değildir.')
    db.add(recipe)
    db.flush()
    days = []
    for index in range(7):
        entries = [{'food_id': identifier, 'grams': grams, 'meal': meal} for meal, identifier, grams in menu]
        if index in {2, 5}:
            entries = [entry for entry in entries if entry['meal'] != 'breakfast']
            entries.append({'food_id': recipe.id, 'grams': 300, 'meal': 'breakfast'})
        days.append(NutritionDayInput(day=index, complete=True, entries=entries))
    snapshots = snapshot_days(db, clinic.id, days)
    row = m.NutritionPlan(relationship_id=care.id, title='Örnek haftalık öğün planı',
        week_start=(now.date() - timedelta(days=now.weekday())).isoformat(), days=snapshots,
        energy=estimate_energy(EnergyInput(method='manual', maintenance_kcal=2200, note='Kurgusal ürün senaryosu için uzman tarafından girilen örnek değer.')))
    db.add(row)
    db.flush()
    db.add(m.NutritionRevision(plan_id=row.id, revision=1, content=serialize_plan(row)))
    db.add(m.MealTemplate(clinic_id=clinic.id, author_id=expert.id, title='Örnek temel öğün listesi', days=snapshot_days(db, clinic.id, days, template=True)))
