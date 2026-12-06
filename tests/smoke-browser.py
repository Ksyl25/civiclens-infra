"""Verify CivicLens in Chromium using a credited demonstration photo."""

import os
from uuid import uuid4

from playwright.sync_api import expect, sync_playwright


def main() -> None:
    base = os.environ["CIVICLENS_TEST_URL"].rstrip("/")
    operator_code = os.environ.pop("CIVICLENS_TEST_OPERATOR_CODE")
    description = f"Exemple fictif · vérification navigateur {uuid4().hex[:6]}."

    with sync_playwright() as playwright:
        browser = playwright.chromium.launch(channel=os.getenv("CIVICLENS_BROWSER", "msedge"))
        mobile = browser.new_context(
            viewport={"width": 390, "height": 844},
            geolocation={"latitude": 50.6312, "longitude": 3.0612},
            permissions=["geolocation"],
        )
        citizen = mobile.new_page()
        citizen.goto(base, wait_until="domcontentloaded", timeout=60_000)
        expect(citizen.get_by_role("heading", name="Nouveau signalement")).to_be_visible()
        assert citizen.evaluate("document.documentElement.scrollWidth <= innerWidth")
        citizen.locator("#filter-commune").select_option("Roubaix")
        demo_marker = citizen.locator(".leaflet-marker-icon.demo").first
        expect(demo_marker).to_be_visible(timeout=30_000)
        demo_marker.click()
        if citizen.locator("#detail button").count():
            citizen.locator("#detail button").first.click()
        expect(citizen.locator("#detail .badge")).to_have_text("Exemple fictif")
        expect(citizen.locator("#detail")).to_contain_text("Roubaix")
        expect(citizen.locator("#detail img")).to_be_visible()
        citizen.wait_for_function("document.querySelector('#detail img').naturalWidth > 0")
        citizen.get_by_role("button", name="Agrandir la photo").dispatch_event("click")
        expect(citizen.locator("#photo-dialog")).to_be_visible()
        citizen.get_by_role("button", name="Fermer la photo").click()
        citizen.locator("#filter-commune").select_option("")
        citizen.locator("#trend-range").select_option("30")
        expect(citizen.locator("#trend-bars meter")).to_have_count(6, timeout=30_000)
        citizen.get_by_label("Afficher les exemples fictifs").uncheck()
        expect(citizen.locator(".leaflet-marker-icon.demo")).to_have_count(0)

        photo = citizen.request.get(base + "/assets/demo/chaussee.jpg", timeout=30_000)
        assert photo.ok
        citizen.locator("#photo").set_input_files({
            "name": "photo-creditee.jpg", "mimeType": "image/jpeg", "buffer": photo.body()
        })
        expect(citizen.locator("#preview-image")).to_be_visible()
        expect(citizen.locator("#file-name")).to_contain_text("photo-creditee.jpg")
        expect(citizen.locator("#description")).to_have_value("")
        citizen.get_by_role("button", name="Utiliser ma position").click()
        expect(citizen.locator("#position-message")).to_contain_text("Position ajoutée")
        citizen.get_by_role("button", name="Envoyer le signalement").click()
        expect(citizen.locator("#confirmation")).to_contain_text("Signalement enregistré", timeout=75_000)
        expect(citizen.locator("#tracked-image")).to_be_visible(timeout=60_000)
        expect(citizen.locator("#original-caption")).to_be_visible(timeout=180_000)
        expect(citizen.locator("#analysis")).to_have_attribute("lang", "fr")
        assert citizen.locator("#analysis").inner_text().strip()
        citizen.get_by_role("button", name="Reprendre dans ma description").click()
        expect(citizen.locator("#edit-description")).to_have_value(citizen.locator("#analysis").inner_text())

        citizen.locator("#edit-description").fill(description)
        citizen.locator("#edit-severity").select_option("moderee")
        citizen.locator("#edit-public").check()
        citizen.get_by_role("button", name="Enregistrer mes précisions").click()
        expect(citizen.locator("#tracking-message")).to_have_text("Précisions enregistrées.")
        published = citizen.locator("#map").get_by_role("button", name=description, exact=True)
        try:
            expect(published).to_be_visible(timeout=45_000)
            published.click()
            expect(citizen.locator("#detail")).to_contain_text(description)
            citizen.wait_for_function("document.querySelector('#detail img')?.naturalWidth > 0")
            published_path = citizen.locator("#detail img").get_attribute("src")
            citizen.get_by_role("button", name="Je confirme que le problème est toujours présent").click()
            expect(citizen.get_by_role("button", name="Confirmation enregistrée")).to_be_visible()
            published.click()
            citizen.get_by_role("button", name="Je confirme que le problème est toujours présent").click()
            expect(citizen.get_by_role("button", name="Déjà confirmé sur ce navigateur")).to_be_visible()

            manager = browser.new_page(viewport={"width": 1200, "height": 900})
            manager.goto(base + "/gestion", wait_until="domcontentloaded", timeout=60_000)
            manager.locator("#code").evaluate("(field, value) => { field.value = value; }", operator_code)
            manager.get_by_role("button", name="Ouvrir l’espace").click()
            panel = manager.locator("article").filter(has_text=description)
            for _ in range(8):
                expect(manager.locator("#dashboard")).to_be_visible(timeout=60_000)
                if panel.count():
                    break
                next_page = manager.get_by_role("button", name="Page suivante")
                if not next_page.is_enabled():
                    break
                with manager.expect_response(lambda response: "/api/gestion/incidents?after=" in response.url):
                    next_page.click()
            expect(panel).to_be_visible()
            panel.get_by_role("button", name="Masquer la fiche et sa photo").click()
            expect(panel).to_contain_text("Masqué par la gestion")
            assert citizen.request.get(base + published_path).status == 404
            panel.get_by_role("button", name="Lever le masquage").click()
            expect(panel).to_contain_text("Publication autorisée")
            assert citizen.request.get(base + published_path).ok
        finally:
            citizen.locator("#edit-public").uncheck()
            citizen.get_by_role("button", name="Enregistrer mes précisions").click()
        expect(published).to_have_count(0, timeout=30_000)
        assert citizen.request.get(base + published_path).status == 404

        panel.get_by_role("button", name="Prendre en charge").click()
        panel.get_by_role("button", name="Marquer résolu").click()
        expect(panel).to_contain_text("Résolu")
        citizen.reload(wait_until="domcontentloaded", timeout=60_000)
        expect(citizen.locator("#intervention")).to_contain_text("Résolu")
        expect(citizen.locator("#intervention-history li")).to_have_count(3)
        expect(citizen.locator("#edit-description")).to_have_value(description)
        print("OK : filtres, agrandissement, tendances, traduction, confirmations uniques, modération et résolution.")


if __name__ == "__main__":
    main()
