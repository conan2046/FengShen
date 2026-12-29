"""人民币直购商品共用的广告券面值。按整单分值向下取整，正价保底一张。"""

CENTS_PER_COUPON = 1000


def gift_cost(cents):
    if type(cents) is not int or cents < 0:
        raise ValueError("商品人民币分值无效")
    return max(1, cents // CENTS_PER_COUPON) if cents else 0
