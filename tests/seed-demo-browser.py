"""Submit ten fictional reports through the public CivicLens interface."""

import json
import os
import re
from pathlib import Path

from playwright.sync_api import expect, sync_playwright


CASES = json.loads(Path(__file__).with_name("demo-cases.json").read_text(encoding="utf-8"))
BASE = os.environ["CIVICLENS_TEST_URL"].rstrip("/")
OPERATOR = os.environ.pop("CIVICLENS_TEST_OPERATOR_CODE")
HEADERS = {"Authorization": f"Bearer {OPERATOR}"}


def title(case):
    return f"Démo CivicLens {case['id']:02} · {case['commune']}. {case['note']}"


def load_state():
    path = Path(os.environ["CIVICLENS_DEMO_CHECKPOINT"])
    states = json.loads(path.read_text(encoding="utf-8")) if path.is_file() else {}
    return path, states


def save_state(path, states):
    path.write_text(json.dumps(states), encoding="utf-8")


def save_details(page):
    with page.expect_response(
        lambda response: response.url == BASE + "/api/incidents/current"
        and response.request.method == "PATCH",
        timeout=30_000,
    ) as save:
        page.get_by_role("button", name="Enregistrer mes précisions").click()
    assert save.value.ok, f"Enregistrement des précisions : HTTP {save.value.status}"
    expect(page.locator("#tracking-message")).to_have_text("Précisions enregistrées.")


def open_demo(page, case, api, checkpoint, states):
    key = str(case["id"])
    first_submission = key not in states
    before = case["id"] % 2 == 0
    if first_submission:
        page.goto(BASE, wait_until="domcontentloaded", timeout=60_000)
        if case["id"] == 1:
            page.get_by_role("button", name="Envoyer le signalement").click()
            expect(page.locator("#submit-message")).to_contain_text("Ajoute une photo")
            page.locator("#photo").set_input_files({
                "name": "fichier-invalide.txt", "mimeType": "text/plain", "buffer": b"invalid"
            })
            expect(page.locator("#submit-message")).to_contain_text("JPEG")
        filename = case["photo"] + ".jpg"
        image = page.request.get(BASE + "/assets/demo/" + filename, timeout=30_000)
        assert image.ok, filename
        page.locator("#photo").set_input_files({
            "name": filename, "mimeType": "image/jpeg", "buffer": image.body()
        })
        expect(page.locator("#preview-image")).to_be_visible()
        expect(page.locator("#file-name")).to_contain_text(filename)
        if before:
            page.locator("#description").fill(title(case))
        else:
            expect(page.locator("#description")).to_have_value("")
        page.locator("#severity").select_option(case["severity"])
        page.context.set_geolocation({"latitude": case["lat"], "longitude": case["lon"]})
        page.get_by_role("button", name="Utiliser ma position").click()
        expect(page.locator("#position-message")).to_contain_text("Position ajoutée")
        with page.expect_response(
            lambda response: response.url == BASE + "/api/incidents" and response.request.method == "POST",
            timeout=75_000,
        ) as submit:
            page.get_by_role("button", name="Envoyer le signalement").click()
        response = submit.value
        assert response.status == 201, f"Signalement {key} : HTTP {response.status}"
        token = response.json()["tracking_token"]
        states[key] = {"token": token}
        save_state(checkpoint, states)
        expect(page.locator("#confirmation")).to_contain_text("Signalement enregistré")
    else:
        token = states[key]["token"]
        page.goto(BASE + "/#suivi=" + token, wait_until="domcontentloaded", timeout=60_000)

    expect(page.locator("#tracked-image")).to_be_visible(timeout=45_000)
    expect(page.locator("#original-caption")).to_be_visible(timeout=120_000)
    expect(page.locator("#analysis")).to_have_attribute("lang", "fr")
    if first_submission:
        expect(page.locator("#edit-description")).to_have_value(title(case) if before else "", timeout=20_000)
    if not before or not first_submission:
        page.locator("#edit-description").fill(title(case))
        save_details(page)

    incident_id = token.split(".", 1)[0]
    flag = api.put(f"{BASE}/api/gestion/incidents/{incident_id}/demo", data={"photo": "demo-" + case["photo"]})
    assert flag.ok, f"Étiquette fictive {key} : HTTP {flag.status}"
    page.locator("#edit-public").check()
    save_details(page)
    if page.locator("#intervention").inner_text().endswith("Résolu"):
        print(f"{key:>2} {case['commune']} — fiche déjà résolue", flush=True)
    else:
        listing = page.request.get(BASE + "/api/map/incidents", timeout=30_000).json()
        demos = [entry for entry in listing["demo"] if entry["id"] == incident_id]
        assert len(demos) == 1 and demos[0]["credit"], f"Signalement fictif {key} absent de la carte"
        assert not any(entry["id"] == incident_id for entry in listing["incidents"])
        photo = page.request.get(BASE + demos[0]["image"], timeout=25_000)
        assert photo.ok and photo.headers.get("content-type") == "image/jpeg"
        print(f"{key:>2} {demos[0]['commune']} — photo, analyse FR, fiche privée et publication fictive vérifiées", flush=True)


def find_card(manager, description):
    panel = manager.locator("article").filter(has_text=description)
    previous = manager.get_by_role("button", name="Page précédente")
    next_page = manager.get_by_role("button", name="Page suivante")
    for _ in range(12):
        if not previous.is_enabled():
            break
        with manager.expect_response(lambda response: "/api/gestion/incidents" in response.url):
            previous.click()
    for _ in range(12):
        if panel.count():
            expect(panel).to_be_visible()
            return panel
        if not next_page.is_enabled():
            break
        with manager.expect_response(lambda response: "/api/gestion/incidents?after=" in response.url):
            next_page.click()
    raise AssertionError("Signalement absent de la gestion")


def verify_management(browser, api, states):
    manager = browser.new_page(viewport={"width": 1200, "height": 900})
    manager.goto(BASE + "/gestion", wait_until="domcontentloaded", timeout=60_000)
    assert manager.request.get(BASE + "/api/gestion/incidents", timeout=30_000).status == 401
    manager.locator("#code").fill("0" * 44)
    manager.get_by_role("button", name="Ouvrir l’espace").click()
    expect(manager.locator("#feedback")).to_have_text("Code de gestion invalide.")
    manager.locator("#code").evaluate("(field, value) => { field.value = value; }", OPERATOR)
    manager.get_by_role("button", name="Ouvrir l’espace").click()
    expect(manager.locator("#dashboard")).to_be_visible(timeout=45_000)

    case = CASES[4]
    panel = find_card(manager, title(case))
    panel.get_by_role("button", name="Afficher la photo du signalement").click()
    expect(panel.get_by_role("img", name="Photo du signalement")).to_be_visible()
    item_id = states[str(case["id"])]["token"].split(".", 1)[0]
    assert manager.request.get(f"{BASE}/api/gestion/incidents/{item_id}/photo").status == 401
    photo_url = f"{BASE}/api/map/incidents/{item_id}/photo"
    panel.get_by_role("button", name="Masquer la fiche et sa photo").click()
    expect(panel).to_contain_text("Masqué par la gestion")
    assert manager.request.get(photo_url).status == 404
    panel.get_by_role("button", name="Lever le masquage").click()
    expect(panel).to_contain_text("Publication autorisée")
    assert manager.request.get(photo_url).ok

    case = CASES[0]
    panel = find_card(manager, title(case))
    item_id = states[str(case["id"])]["token"].split(".", 1)[0]
    progress = panel.get_by_role("button", name="Prendre en charge")
    if progress.is_visible():
        denied = api.put(f"{BASE}/api/gestion/incidents/{item_id}/status", data={"status": "resolu"})
        assert denied.status == 409, "Une intervention ne doit pas sauter directement à Résolu."
        progress.click()
    resolve = panel.get_by_role("button", name="Marquer résolu")
    if not panel.locator("p").filter(has_text=re.compile(r"^Résolu ·")).is_visible():
        expect(resolve).to_be_visible(timeout=15_000)
        resolve.click()
    expect(panel).to_contain_text("Résolu")
    citizen = browser.new_page()
    citizen.goto(BASE + "/#suivi=" + states["1"]["token"], wait_until="domcontentloaded", timeout=60_000)
    expect(citizen.locator("#intervention")).to_contain_text("Résolu")
    expect(citizen.locator("#intervention-history li")).to_have_count(3)

    for case in CASES[1:4]:
        panel = find_card(manager, title(case))
        progress = panel.get_by_role("button", name="Prendre en charge")
        if progress.is_visible():
            progress.click()
        expect(panel).to_contain_text("En cours")

    final = manager.request.get(BASE + "/api/map/incidents").json()
    ids = {value["token"].split(".", 1)[0] for value in states.values()}
    assert len(ids) == 10
    assert len([item for item in final["demo"] if item["id"] in ids]) == 9
    assert not any(item["id"] in ids for item in final["incidents"])
    print("Gestion : accès refusé sans code et avec code erroné, photo protégée, masquage réversible, 3 en cours, 1 résolu, 9 points fictifs.", flush=True)

    citizen.goto(BASE + "/#explorer", wait_until="domcontentloaded", timeout=60_000)
    citizen.locator("#filter-search").fill("Démo CivicLens 05")
    point = citizen.locator("#point-list").get_by_role("button", name=title(CASES[4]), exact=False)
    expect(point).to_be_visible(timeout=30_000)
    point.click()
    expect(citizen.locator("#detail .badge")).to_have_text("Exemple fictif")
    button = citizen.get_by_role("button", name="Je confirme que le problème est toujours présent")
    button.click()
    expect(citizen.get_by_role("button", name="Confirmation enregistrée")).to_be_visible()
    point.click()
    button.click()
    expect(citizen.get_by_role("button", name="Déjà confirmé sur ce navigateur")).to_be_visible()
    print("Carte : fiche fictive retrouvée par recherche, confirmation enregistrée et doublon bloqué.", flush=True)


def main():
    checkpoint, states = load_state()
    with sync_playwright() as playwright:
        browser = playwright.chromium.launch(channel="msedge")
        api = playwright.request.new_context(extra_http_headers=HEADERS, timeout=30_000)
        for case in CASES:
            context = browser.new_context(
                viewport={"width": 390, "height": 844} if case["id"] % 2 else {"width": 1250, "height": 850},
                permissions=["geolocation"],
            )
            try:
                open_demo(context.new_page(), case, api, checkpoint, states)
            finally:
                context.close()
        verify_management(browser, api, states)


if __name__ == "__main__":
    main()
