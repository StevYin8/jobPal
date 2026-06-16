from app.services.job_service import normalize_city_option


def test_normalize_city_option_extracts_city_from_detail_address():
    assert normalize_city_option("【上海】自由贸易试验区临港新片区江山路5000号") == "上海"
    assert normalize_city_option("(上海) 自由贸易试验区栓桥路555号") == "上海"
    assert normalize_city_option("上海职场 宝山路1999号上海科技绿洲24幢11楼") == "上海"


def test_normalize_city_option_rejects_address_noise_and_codes():
    dirty_values = [
        "13",
        "3楼",
        "619",
        "979",
        "安亭镇安拓路56号汽车创新港9号楼2单元",
        "阿尔巴尼亚",
        "江苏省",
    ]

    for value in dirty_values:
        assert normalize_city_option(value) == ""


def test_normalize_city_option_keeps_real_city_names():
    assert normalize_city_option("上海市") == "上海"
    assert normalize_city_option("深圳") == "深圳"
    assert normalize_city_option("浦东新区") == "上海"
    assert normalize_city_option("tokyo") == "日本-东京"
