import database


PISHFARZ = [
    ("درس و دانشگاه", "#7c5cff"),
    ("کار", "#2dd4a7"),
    ("ورزش و سلامتی", "#fbbf24"),
    ("خانه و خانواده", "#38bdf8"),
    ("شخصی", "#f472b6"),
    ("خرید و کارهای بیرون", "#ff7847"),
]


def hame(karbar_id):
    return database.bekhoon(
        "SELECT * FROM dasteha WHERE karbar_id = ? ORDER BY tartib, id",
        (karbar_id,),
    )


def ba_id(daste_id):
    return database.bekhoon("SELECT * FROM dasteha WHERE id = ?", (daste_id,), yeki=True)


def sakhtan(karbar_id, esm, rang, tartib=0):
    return database.benevis(
        "INSERT INTO dasteha (karbar_id, esm, rang, tartib) VALUES (?, ?, ?, ?)",
        (karbar_id, esm.strip(), rang, tartib),
    )


def hazf(daste_id):
    database.benevis("UPDATE karha SET daste_id = NULL WHERE daste_id = ?", (daste_id,))
    database.benevis("DELETE FROM dasteha WHERE id = ?", (daste_id,))


def pishfarz_bede(karbar_id):
    if hame(karbar_id):
        return
    for i, (esm, rang) in enumerate(PISHFARZ):
        sakhtan(karbar_id, esm, rang, i)