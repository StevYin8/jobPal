#!/usr/bin/env python3
"""Refresh static homepage company logos from Logo.dev."""
from __future__ import annotations

import os
import sys
import tempfile
from pathlib import Path
from urllib.parse import quote

import httpx
from dotenv import load_dotenv


APP_DIR = Path(__file__).resolve().parents[2]
LOGO_DIR = APP_DIR / "app" / "web" / "assets" / "company-logos"

COMPANY_LOGO_DOMAINS = [
    ("alibaba", "alibaba.com"),
    ("tencent", "tencent.com"),
    ("bytedance", "bytedance.com"),
    ("meituan", "meituan.com"),
    ("jd", "jd.com"),
    ("pdd", "pinduoduo.com"),
    ("baidu", "baidu.com"),
    ("huawei", "huawei.com"),
    ("xiaomi", "mi.com"),
    ("nio", "nio.com"),
    ("byd", "byd.com"),
    ("dji", "dji.com"),
    ("netease", "163.com"),
    ("kuaishou", "kuaishou.com"),
    ("bilibili", "bilibili.com"),
    ("mihoyo", "mihoyo.com"),
    ("cmb", "cmbchina.com"),
    ("ant_group", "antgroup.com"),
    ("cainiao", "cainiao.com"),
    ("taotian", "taobao.com"),
    ("douyin", "douyin.com"),
    ("volcengine", "volcengine.com"),
    ("tencent_cloud", "tencentcloud.com"),
    ("xiaohongshu", "xiaohongshu.com"),
    ("didi", "didiglobal.com"),
    ("ctrip", "trip.com"),
    ("beike", "ke.com"),
    ("dewu", "dewu.com"),
    ("lark", "larksuite.com"),
    ("iqiyi", "iqiyi.com"),
    ("mango_tv", "mgtv.com"),
    ("douyu", "douyu.com"),
    ("eleme", "ele.me"),
    ("autohome", "autohome.com.cn"),
    ("youzan", "youzan.com"),
    ("weimob", "weimob.com"),
    ("ximalaya", "ximalaya.com"),
    ("zuoyebang", "zuoyebang.com"),
    ("yuanfudao", "yuanfudao.com"),
    ("lenovo", "lenovo.com"),
    ("oppo", "oppo.com"),
    ("vivo", "vivo.com"),
    ("honor", "honor.com"),
    ("midea", "midea.com"),
    ("gree", "gree.com"),
    ("haier", "haier.com"),
    ("tcl", "tcl.com"),
    ("catl", "catl.com"),
    ("xpeng", "xpeng.com"),
    ("geely", "geelyauto.com.hk"),
    ("changan", "changan.com.cn"),
    ("gac", "gac.com.cn"),
    ("zeekr", "zeekrlife.com"),
    ("leapmotor", "leapmotor.com"),
    ("roborock", "roborock.com"),
    ("ecovacs", "ecovacs.com"),
    ("sensetime", "sensetime.com"),
    ("deepseek", "deepseek.com"),
    ("moonshot", "kimi.com"),
    ("zhipuai", "zhipuai.cn"),
    ("minimax", "minimax.io"),
    ("modelbest", "modelbest.cn"),
    ("horizon", "horizon.cc"),
    ("cambricon", "cambricon.com"),
    ("boe", "boe.com"),
    ("citic", "citic.com"),
    ("china_mobile", "10086.cn"),
]


def _logo_url(domain: str, token: str) -> str:
    return (
        f"https://img.logo.dev/{quote(domain, safe='')}"
        f"?token={quote(token, safe='')}&size=512&format=png&retina=true&fallback=404"
    )


def _looks_like_png(path: Path) -> bool:
    return path.read_bytes()[:8] == b"\x89PNG\r\n\x1a\n"


def main() -> int:
    load_dotenv(APP_DIR / ".env", override=False)
    token = (os.environ.get("LOGO_DEV_TOKEN") or "").strip()
    if not token:
        print("LOGO_DEV_TOKEN is missing. Put it in JobPal-backend/.env or export it before running.", file=sys.stderr)
        return 2

    LOGO_DIR.mkdir(parents=True, exist_ok=True)
    timeout = httpx.Timeout(20.0, connect=8.0)
    ok = 0
    failed: list[str] = []
    with httpx.Client(timeout=timeout, follow_redirects=True) as client:
        for slug, domain in COMPANY_LOGO_DOMAINS:
            url = _logo_url(domain, token)
            target = LOGO_DIR / f"{slug}.png"
            try:
                response = client.get(url, headers={"Accept": "image/png,image/*;q=0.8"})
                if response.status_code >= 400:
                    raise RuntimeError(f"HTTP {response.status_code}")
                with tempfile.NamedTemporaryFile(delete=False, suffix=".png") as tmp:
                    tmp.write(response.content)
                    tmp_path = Path(tmp.name)
                if not _looks_like_png(tmp_path):
                    tmp_path.unlink(missing_ok=True)
                    raise RuntimeError(response.headers.get("content-type") or "not a png")
                tmp_path.replace(target)
                ok += 1
                print(f"ok {slug} <- {domain}")
            except Exception as exc:
                failed.append(f"{slug} ({domain}): {exc}")

    print(f"\nUpdated {ok}/{len(COMPANY_LOGO_DOMAINS)} logos.")
    if failed:
        print("\nFailed:")
        for item in failed:
            print(f"- {item}")
    return 1 if failed else 0


if __name__ == "__main__":
    raise SystemExit(main())
