"""三个活动页的礼包从原始人民币分值折算。其它商品沿用各自规则。"""


def gift_cost(cents):
    if type(cents) is not int or cents < 0:
        raise ValueError("礼包人民币分值无效")
    return max(1, cents // 1000) if cents else 0


def coupon_price(product, cents, unit):
    # 券价索引还包括基金、坊市等商品，不能整体重定价。
    group, slot = divmod(product, 100)
    if (401 <= group <= 407 and 1 <= slot <= 4 or
            product in (41101, 41105) or 412 <= group <= 417 and 1 <= slot <= 7 or
            group == 510 and 1 <= slot <= 7):
        return gift_cost(cents)
    return (cents + unit - 1) // unit
