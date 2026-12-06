import os
import urllib.request

PAYE = "https://raw.githubusercontent.com/microsoft/fluentui-emoji/main/assets"
POOSHE = os.path.join("static", "img", "estiker")

ESTIKERHA = {
    "chip_aram.png": "Relieved face/3D/relieved_face_3d.png",
    "chip_shad.png": "Beaming face with smiling eyes/3D/beaming_face_with_smiling_eyes_3d.png",
    "chip_porenerzhi.png": "High voltage/3D/high_voltage_3d.png",
    "chip_ghadrdan.png": "Folded hands/Default/3D/folded_hands_3d_default.png",
    "chip_omidvar.png": "Seedling/3D/seedling_3d.png",
    "chip_bihosele.png": "Expressionless face/3D/expressionless_face_3d.png",
    "chip_mozlarab.png": "Anxious face with sweat/3D/anxious_face_with_sweat_3d.png",
    "chip_asabi.png": "Angry face/3D/angry_face_3d.png",
    "chip_ghamgin.png": "Crying face/3D/crying_face_3d.png",
    "chip_esteres.png": "Exploding head/3D/exploding_head_3d.png",
    "chip_khastezehni.png": "Face with spiral eyes/3D/face_with_spiral_eyes_3d.png",
    "chip_tanha.png": "Pensive face/3D/pensive_face_3d.png",
    "chip_sardard.png": "Face with head-bandage/3D/face_with_head-bandage_3d.png",
    "chip_badandard.png": "Bone/3D/bone_3d.png",
    "chip_khastegi.png": "Yawning face/3D/yawning_face_3d.png",
    "chip_sargije.png": "Dizzy/3D/dizzy_3d.png",
    "chip_tahavo.png": "Nauseated face/3D/nauseated_face_3d.png",
    "chip_bieshtehai.png": "Fork and knife with plate/3D/fork_and_knife_with_plate_3d.png",
    "chip_porkhori.png": "Hamburger/3D/hamburger_3d.png",
    "chip_nafkh.png": "Balloon/3D/balloon_3d.png",
    "chip_deldard.png": "Persevering face/3D/persevering_face_3d.png",
    "chip_govaresh.png": "Cyclone/3D/cyclone_3d.png",
    "chip_bikhabi.png": "Crescent moon/3D/crescent_moon_3d.png",
    "chip_hichalamat.png": "Check mark button/3D/check_mark_button_3d.png",
    "chip_khabrahat.png": "Sleeping face/3D/sleeping_face_3d.png",
    "chip_khabmonghate.png": "Last quarter moon/3D/last_quarter_moon_3d.png",
    "chip_jighad.png": "Owl/3D/owl_3d.png",
    "dore_kam.png": "Droplet/3D/droplet_3d.png",
    "dore_motevaset.png": "Sweat droplets/3D/sweat_droplets_3d.png",
    "dore_ziad.png": "Water wave/3D/water_wave_3d.png",
    "dore_keramp.png": "Collision/3D/collision_3d.png",
    "dore_kamardard.png": "Grimacing face/3D/grimacing_face_3d.png",
    "dore_sine.png": "Growing heart/3D/growing_heart_3d.png",
    "dore_pof.png": "Blowfish/3D/blowfish_3d.png",
    "dore_joosh.png": "Red circle/3D/red_circle_3d.png",
    "dore_moo.png": "Shower/3D/shower_3d.png",
    "dore_meyl_ziad.png": "Sparkling heart/3D/sparkling_heart_3d.png",
    "dore_meyl_kam.png": "Broken heart/3D/broken_heart_3d.png",
    "dore_mosaken.png": "Pill/3D/pill_3d.png",
}


def daryaft():
    os.makedirs(POOSHE, exist_ok=True)
    movafagh, khata = 0, 0
    for fayl, masir in ESTIKERHA.items():
        maghsad = os.path.join(POOSHE, fayl)
        if os.path.exists(maghsad):
            print("hast:", fayl)
            movafagh += 1
            continue
        url = PAYE + "/" + masir.replace(" ", "%20")
        try:
            urllib.request.urlretrieve(url, maghsad)
            print("daryaft shod:", fayl)
            movafagh += 1
        except Exception as e:
            print("KHATA:", fayl, e)
            khata += 1
    print(f"\n{movafagh} estiker amade, {khata} khata")


if __name__ == "__main__":
    daryaft()