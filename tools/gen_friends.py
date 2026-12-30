"""달곰 다섯 명의 보행 시트를 생성한다."""
import os

from gen_characters import OUT, player_sheet


if __name__ == "__main__":
    for hero in ("moon", "star", "frost", "ember", "shade"):
        sheet = player_sheet(hero)
        assert sheet.size == (128, 180)
        name = "player_sheet" if hero == "moon" else "friend_" + hero
        sheet.save(os.path.join(OUT, name + ".png"))
