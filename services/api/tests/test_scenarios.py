import pytest
from fastapi.testclient import TestClient

from eftr.app import create_app
from eftr.scenarios import seed_scenarios


def test_scenarios_keep_clinical_history_and_account_boundaries(tmp_path, monkeypatch):
    monkeypatch.setenv("EFTR_DATA_DIR", str(tmp_path))
    app = create_app(f"sqlite:///{tmp_path / 'scenarios.db'}", tmp_path)
    with app.state.sessions() as db:
        manifest = seed_scenarios(db)
        db.commit()
        with pytest.raises(SystemExit):
            seed_scenarios(db)
    with TestClient(app) as client:
        def login(scenario, position):
            account = manifest["scenarios"][scenario]["accounts"][position]
            response = client.post("/v1/auth/login", json={key: account[key] for key in ("email", "password")})
            assert response.status_code == 200
            return {"Authorization": "Bearer " + response.json()["token"]}

        expert = login(0, 0)
        patient = login(0, 1)
        dietitian = login(1, 0)
        elif_patient = login(1, 1)
        relationships = client.get("/v1/relationships", headers=expert).json()
        pending = next(row for row in relationships if row["status"] == "pending")
        assert not {"diagnosis", "last_assessment_at", "active_program_count"} & pending.keys()
        deniz = next(row for row in relationships if row["patient_name"] == "Deniz Yılmaz")
        assert deniz["diagnosis"] == "Mekanik boyun ağrısı"
        assert deniz["active_program_count"] == 1
        path = f"/v1/relationships/{deniz['id']}"
        ftr = client.get(path, headers=patient).json()
        assert len(ftr["assessments"]) == 6
        assert all("private_note" not in visit for visit in ftr["assessments"])
        assert all("private_note" in visit for visit in client.get(path, headers=expert).json()["assessments"])
        assert client.get(path, headers=dietitian).status_code == 404
        assert client.get(path, headers=elif_patient).status_code == 404
        assert any(reading["value"] is None for visit in ftr["assessments"] for reading in visit["values"])
        assert any(entry["pain"] == 0 for entry in ftr["completions"])
        assert {entry["state"] for entry in ftr["completions"]} == {"completed", "partial", "unable"}
        assert {entry["program_revision"] for entry in ftr["completions"]} == {1, 2}
        program = ftr["programs"][0]
        assert program["history"][0]["items"][0]["name"] != program["items"][0]["name"]

        nutrition_care = client.get("/v1/relationships", headers=elif_patient).json()[0]
        diet_path = f"/v1/relationships/{nutrition_care['id']}"
        nutrition = client.get(diet_path, headers=elif_patient).json()
        assert len(nutrition["assessments"]) == 5
        assert len(nutrition["metrics"]) == 4
        assert all(entry["pain"] is None for entry in nutrition["completions"])
        assert nutrition["programs"][0]["kind"] == "nutrition"
        assert client.get(diet_path, headers=expert).status_code == 404
        dual_cares = client.get("/v1/relationships", headers=patient).json()
        assert {row["specialty"] for row in dual_cares} == {"nutrition", "physiotherapy"}
    app.state.engine.dispose()
