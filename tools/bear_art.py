"""달곰의 5방향 보행 프레임. 왼쪽은 게임에서 좌우 반전한다."""
from PIL import Image, ImageDraw


def bear_frame(direction, f, hero="moon"):
    fur, shade, light, scarf, fold = {
        "moon": ("#ffe6bd", "#dfa275", "#fff6dc", "#f04c49", "#a12a41"),
        "star": ("#adcaf9", "#7086cb", "#edf8ff", "#4462cb", "#29286c"),
        "frost": ("#dafaff", "#80c4e3", "#ffffff", "#15bcbb", "#146589"),
        "ember": ("#ffb660", "#ce633c", "#ffe5ad", "#dd3930", "#88213b"),
        "shade": ("#9282ca", "#51447d", "#e0caf7", "#573490", "#311d5a"),
    }[hero]
    img = Image.new("RGBA", (32, 36))
    d = ImageDraw.Draw(img)
    ink, gold = "#271c35", "#ffcd54"
    row = ("front", "front_diag", "side", "back_diag", "back").index(direction)
    turn = (0, 3, 6, 3, 0)[row]
    step = (0, 1, 0, -1)[f]
    y = -abs(step)

    def oval(x, h, w, r, color, edge=None):
        d.ellipse((x-w, h-r+y, x+w, h+r+y), color, edge)

    def shape(points, color, edge=ink):
        d.polygon([(x, h+y) for x, h in points], color, edge)

    # 한 발은 바닥에 두고 반대 발을 들어 올린다.
    for side in (-1, 1):
        foot = 16 + side * (5 if row != 2 else 1 + step*4)
        lift = max(0, side*step)*2
        d.ellipse((foot-4, 28-lift, foot+3, 34-lift), shade, ink)
    oval(16, 25, 9, 7, shade, ink)
    oval(16, 24, 8, 6, fur)
    if row < 3:
        oval(16+turn, 26, 5 if row != 2 else 2, 4, light)
    else:
        oval(16-turn, 29, 3, 3, light, ink)
    for side in (-1, 1):
        if row == 2 and side == 1:
            continue
        x = 16 + side*9 if row != 2 else 15-step*4
        oval(x, 25+step*side, 3, 4, shade, ink)
        oval(x, 24+step*side, 2, 3, fur)
    shape([(10, 20), (2, 25+step), (5, 26+step), (3, 30+step), (12, 26)], fold)
    oval(16, 21, 10, 4, fold, ink)
    oval(16, 21, 9, 3, scarf)
    oval(21+turn//2, 23, 2, 2, gold, ink)
    # 둥근 귀와 볼을 겹쳐 그린다.
    for x in ((9, 21) if row == 2 else (7, 25)):
        oval(x, 7, 5, 5, fur, ink)
        oval(x, 7, 3, 3, shade)
        oval(x, 8, 2, 2, "#f1938a")
    width = 12 if row == 2 else 15
    oval(16, 13, width, 11, shade, ink)
    oval(16, 12, width-1, 10, fur)
    oval(13, 5, 3, 1, light)
    if row < 3:
        cx = 16+turn
        for x in ([21] if row == 2 else [cx-6, cx+6]):
            if hero == "ember" or (hero == "shade" and x > cx):
                d.line([(x-2, 15+y), (x, 13+y), (x+2, 15+y)], ink, 2)
            else:
                oval(x, 14, 2, 2, ink)
                d.point((x-1, 13+y), "white")
                d.point((x+1, 15+y), "#ba8590")
            oval(x-2 if x < cx else x+1, 18, 2, 1, "#ff9286")
        nose = 27 if row == 2 else cx
        oval(nose-1 if row == 2 else nose, 18, 4, 3, light)
        oval(nose, 16, 1, 0, ink)
        if hero in ("moon", "ember", "shade"):
            oval(nose, 19, 2, 2, ink)
            oval(nose, 20, 1, 1, "#ff7590")
        else:
            d.line([(nose-2, 18+y), (nose-1, 19+y), (nose, 18+y), (nose+1, 19+y), (nose+2, 18+y)], ink)
    # 고유 장식은 뒷모습에서도 식별되도록 귀와 정수리에 배치한다.
    if hero == "moon":
        oval(8, 8, 3, 3, "#d48232")
        oval(8, 7, 2, 2, gold)
        oval(9, 6, 2, 2, fur)
    elif hero == "star":
        shape([(8, 1), (10, 5), (14, 6), (11, 8), (11, 12), (8, 10),
               (5, 12), (5, 8), (2, 6), (6, 5)], gold)
        oval(8, 7, 1, 1, light)
    elif hero == "frost":
        shape([(9, 4), (14, 6), (16, 1), (19, 6), (23, 4), (21, 9), (11, 9)], "#68dfee")
        shape([(16, 3), (18, 6), (16, 9), (14, 6)], "white", "#2183bf")
    elif hero == "ember":
        shape([(10, 9), (9, 4), (13, 6), (16, 1), (18, 5), (22, 3), (20, 9)], scarf)
        shape([(13, 9), (16, 5), (18, 9)], gold, gold)
    else:
        shape([(11, 9), (3, 3), (4, 8), (1, 8), (7, 13)], fold)
        oval(9, 9, 2, 2, "#efa6ff", ink)
    return img
