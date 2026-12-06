from pathlib import Path
import sys
import urllib.request
import urllib.parse
import concurrent.futures
import tempfile

try:
    from PIL import Image
except ImportError:
    print("First run: python -m pip install Pillow")
    raise SystemExit(1)

PAYE = "https://raw.githubusercontent.com/microsoft/fluentui-emoji/main/assets/"
POOSHE = Path(__file__).resolve().parent / "static" / "img" / "estiker"
ESTIKERHA = {'chip_aram.png': 'Relieved face/3D/relieved_face_3d.png', 'chip_shad.png': 'Beaming face with smiling eyes/3D/beaming_face_with_smiling_eyes_3d.png', 'chip_porenerzhi.png': 'High voltage/3D/high_voltage_3d.png', 'chip_ghadrdan.png': 'Folded hands/Default/3D/folded_hands_3d_default.png', 'chip_omidvar.png': 'Seedling/3D/seedling_3d.png', 'chip_bihosele.png': 'Expressionless face/3D/expressionless_face_3d.png', 'chip_mozlarab.png': 'Anxious face with sweat/3D/anxious_face_with_sweat_3d.png', 'chip_asabi.png': 'Angry face/3D/angry_face_3d.png', 'chip_ghamgin.png': 'Crying face/3D/crying_face_3d.png', 'chip_esteres.png': 'Exploding head/3D/exploding_head_3d.png', 'chip_khastezehni.png': 'Face with spiral eyes/3D/face_with_spiral_eyes_3d.png', 'chip_tanha.png': 'Pensive face/3D/pensive_face_3d.png', 'chip_sardard.png': 'Face with head-bandage/3D/face_with_head-bandage_3d.png', 'chip_badandard.png': 'Bone/3D/bone_3d.png', 'chip_khastegi.png': 'Yawning face/3D/yawning_face_3d.png', 'chip_sargije.png': 'Dizzy/3D/dizzy_3d.png', 'chip_tahavo.png': 'Nauseated face/3D/nauseated_face_3d.png', 'chip_bieshtehai.png': 'Fork and knife with plate/3D/fork_and_knife_with_plate_3d.png', 'chip_porkhori.png': 'Hamburger/3D/hamburger_3d.png', 'chip_nafkh.png': 'Balloon/3D/balloon_3d.png', 'chip_deldard.png': 'Persevering face/3D/persevering_face_3d.png', 'chip_govaresh.png': 'Cyclone/3D/cyclone_3d.png', 'chip_bikhabi.png': 'Crescent moon/3D/crescent_moon_3d.png', 'chip_hichalamat.png': 'Check mark button/3D/check_mark_button_3d.png', 'chip_khabrahat.png': 'Sleeping face/3D/sleeping_face_3d.png', 'chip_khabmonghate.png': 'Last quarter moon/3D/last_quarter_moon_3d.png', 'chip_jighad.png': 'Owl/3D/owl_3d.png', 'dore_kam.png': 'Droplet/3D/droplet_3d.png', 'dore_motevaset.png': 'Sweat droplets/3D/sweat_droplets_3d.png', 'dore_ziad.png': 'Water wave/3D/water_wave_3d.png', 'dore_keramp.png': 'Collision/3D/collision_3d.png', 'dore_kamardard.png': 'Grimacing face/3D/grimacing_face_3d.png', 'dore_sine.png': 'Growing heart/3D/growing_heart_3d.png', 'dore_pof.png': 'Blowfish/3D/blowfish_3d.png', 'dore_joosh.png': 'Red circle/3D/red_circle_3d.png', 'dore_moo.png': 'Shower/3D/shower_3d.png', 'dore_meyl_ziad.png': 'Sparkling heart/3D/sparkling_heart_3d.png', 'dore_meyl_kam.png': 'Broken heart/3D/broken_heart_3d.png', 'dore_mosaken.png': 'Pill/3D/pill_3d.png', 'period_blood.png': 'Drop of blood/3D/drop_of_blood_3d.png', 'period_pinkheart.png': 'Pink heart/3D/pink_heart_3d.png', 'period_bandage.png': 'Adhesive bandage/3D/adhesive_bandage_3d.png', 'period_flower.png': 'Cherry blossom/3D/cherry_blossom_3d.png', 'period_hot.png': 'Hot springs/3D/hot_springs_3d.png', 'period_walk.png': 'Person walking/Default/3D/person_walking_3d_default.png', 'period_rest.png': 'Sleeping face/3D/sleeping_face_3d.png', 'period_skin.png': 'Lotion bottle/3D/lotion_bottle_3d.png', 'period_hair.png': 'Hair pick/3D/hair_pick_3d.png', 'period_itch.png': 'Face with medical mask/3D/face_with_medical_mask_3d.png', 'period_check.png': 'Check mark button/3D/check_mark_button_3d.png', 'period_tissue.png': 'Roll of paper/3D/roll_of_paper_3d.png', 'period_bubbles.png': 'Bubbles/3D/bubbles_3d.png', 'period_sweet.png': 'Shortcake/3D/shortcake_3d.png', 'period_sweat.png': 'Downcast face with sweat/3D/downcast_face_with_sweat_3d.png', 'period_sneeze.png': 'Sneezing face/3D/sneezing_face_3d.png'}


def daryaft(fayl, masir):
    for talash in range(3):
        try:
            req = urllib.request.Request(PAYE + urllib.parse.quote(masir), headers={"User-Agent": "Planner-Asset-Downloader"})
            with urllib.request.urlopen(req, timeout=30) as response:
                data = response.read()
            with tempfile.NamedTemporaryFile(dir=POOSHE, suffix=".png", delete=False) as tmp:
                tmp.write(data)
                name = Path(tmp.name)
            try:
                with Image.open(name) as im:
                    assert im.format == "PNG"
                    im.verify()
                name.replace(POOSHE / fayl)
            finally:
                name.unlink(missing_ok=True)
            return fayl, True
        except Exception as e:
            if talash == 2:
                return fayl + ": " + str(e), False


def sakhte_khatreha():
    with Image.open(POOSHE / "period_blood.png") as original:
        blood = original.convert("RGBA")
    for name, count in [("period_blood_low.png", 1), ("period_blood_mid.png", 2), ("period_blood_high.png", 3)]:
        canvas = Image.new("RGBA", (180, 120))
        tile = blood.resize((78, 78), Image.Resampling.LANCZOS)
        for i in range(count):
            canvas.alpha_composite(tile, (int((180 - (78 + (count - 1) * 42)) / 2 + i * 42), 20))
        canvas.save(POOSHE / name)
    canvas = Image.new("RGBA", (128, 128))
    canvas.alpha_composite(blood.resize((42, 42), Image.Resampling.LANCZOS), (43, 43))
    canvas.save(POOSHE / "period_spot.png")


def main():
    POOSHE.mkdir(parents=True, exist_ok=True)
    print("Saving to:", POOSHE)
    with concurrent.futures.ThreadPoolExecutor(max_workers=4) as pool:
        results = list(pool.map(lambda item: daryaft(*item), ESTIKERHA.items()))
    errors = [name for name, ok in results if not ok]
    for name, ok in results:
        print("OK" if ok else "FAILED", name)
    if errors:
        print("Some downloads failed. Run this script again.")
        raise SystemExit(1)
    sakhte_khatreha()
    try:
        with urllib.request.urlopen("https://raw.githubusercontent.com/microsoft/fluentui-emoji/main/LICENSE", timeout=30) as response:
            (POOSHE / "FLUENT_EMOJI_LICENSE.txt").write_bytes(response.read())
    except Exception as e:
        print("License download failed:", e)
        raise SystemExit(1)
    print("DONE: 55 downloads + 4 red blood/spotting images. No database files changed.")


if __name__ == "__main__":
    main()
