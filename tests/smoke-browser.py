"""Verify the deployed citizen and management screens in a Chromium browser."""

import io
import os
from uuid import uuid4

from PIL import Image, ImageDraw
from playwright.sync_api import expect, sync_playwright


def demo_photo() -> dict:
    image = Image.new("RGB", (640, 480), "#65696d")
    draw = ImageDraw.Draw(image)
    draw.ellipse((220, 210, 420, 350), fill="#292c30")
    stream = io.BytesIO()
    image.save(stream, "JPEG")
    return {"name": "route-synthetique.jpg", "mimeType": "image/jpeg", "buffer": stream.getvalue()}


def main() -> None:
    base = os.environ["CIVICLENS_TEST_URL"].rstrip("/")
    operator_code = os.environ.pop("CIVICLENS_TEST_OPERATOR_CODE")
    description = f"Vérification navigateur {uuid4().hex[:6]}. Un nid-de-poule sur la chaussée."

    with sync_playwright() as playwright:
        browser = playwright.chromium.launch(channel=os.getenv("CIVICLENS_BROWSER", "msedge"))
        mobile = browser.new_context(
            viewport={"width": 390, "height": 844},
            geolocation={"latitude": 50.6312, "longitude": 3.0612},
            permissions=["geolocation"],
        )
        citizen = mobile.new_page()
        citizen.goto(base, wait_until="domcontentloaded", timeout=60_000)
        expect(citizen.get_by_role("heading", name="Signaler un problème urbain")).to_be_visible()
        assert citizen.evaluate("document.documentElement.scrollWidth <= innerWidth")
        citizen.locator("#photo").set_input_files(demo_photo())
        citizen.get_by_label("Description").fill(description)
        citizen.get_by_role("button", name="Ajouter ma position").click()
        expect(citizen.locator("#location-message")).to_contain_text("Position ajoutée")
        citizen.get_by_role("button", name="Envoyer le signalement").click()
        expect(citizen.get_by_role("heading", name="Suivi du signalement")).to_be_visible(timeout=75_000)
        expect(citizen.locator("#analysis")).to_contain_text("Chaussée", timeout=150_000)
        citizen.get_by_label("Catégorie retenue").select_option("trottoir")
        citizen.get_by_role("button", name="Enregistrer la catégorie").click()
        expect(citizen.locator("#message")).to_have_text("Catégorie enregistrée.")

        manager = browser.new_page(viewport={"width": 1200, "height": 900})
        manager.goto(base + "/gestion", wait_until="domcontentloaded", timeout=60_000)
        # Set the password without recording the value in Playwright action diagnostics.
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
        manager.get_by_role("button", name="Afficher la carte").click()
        expect(manager.locator("#map .leaflet-marker-icon").first).to_be_visible(timeout=30_000)
        expect(manager.locator("#map .leaflet-tile-loaded").first).to_be_visible(timeout=30_000)
        panel.get_by_role("button", name="Prendre en charge").click()
        panel.get_by_role("button", name="Marquer résolu").click()
        expect(panel).to_contain_text("Résolu")

        citizen.reload(wait_until="domcontentloaded", timeout=60_000)
        expect(citizen.locator("#intervention")).to_contain_text("Résolu")
        expect(citizen.locator("#intervention-history li")).to_have_count(3)
        expect(citizen.get_by_label("Catégorie retenue")).to_have_value("trottoir")
        print("OK : formulaire mobile, analyse, correction, carte, gestion et historique citoyen.")


if __name__ == "__main__":
    main()
