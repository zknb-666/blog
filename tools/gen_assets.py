# -*- coding: utf-8 -*-
"""生成第四阶段系列文章的封面图，并复用/转换课程资料里的原理图。"""
import shutil
from pathlib import Path
import numpy as np
from PIL import Image, ImageDraw, ImageFont, ImageFilter

SRC = Path(r"D:\第四阶段")
ROOT = Path(r"C:\Users\28654\Desktop\12\blog")
BASE = ROOT / "images" / "posts" / "20261227"

FONT_BOLD = r"C:\Windows\Fonts\msyhbd.ttc"
FONT_REG = r"C:\Windows\Fonts\msyh.ttc"

# slug, 章节号, 中文短标题, 英文副标题, 主色(亮), 深色
CHAPTERS = [
    ("overview", "00", "嵌入式开发与数模电基础", "Embedded Basics", "#6366F1", "#141033"),
    ("gpio",     "01", "GPIO 与开发环境", "General Purpose I/O", "#10B981", "#062B23"),
    ("interrupt","02", "中断机制与外部中断", "Interrupt & NVIC", "#EF4444", "#2A0A0A"),
    ("timer",    "03", "定时器与 PWM", "Timer / SysTick / PWM", "#3B82F6", "#0A1E3B"),
    ("uart",     "04", "串口通信", "UART / USART", "#8B5CF6", "#231045"),
    ("adc-dac",  "05", "ADC 与 DAC", "Analog <-> Digital", "#06B6D4", "#062E38"),
    ("iic",      "06", "I2C 总线", "Inter-Integrated Circuit", "#22C55E", "#052E16"),
    ("spi",      "07", "SPI 总线", "Serial Peripheral Interface", "#EC4899", "#330A1F"),
    ("can",      "08", "CAN 总线", "Controller Area Network", "#F59E0B", "#2E1D05"),
    ("ucosiii",  "09", "实时操作系统", "uC/OS-III / FreeRTOS / LiteOS", "#818CF8", "#171441"),
    ("lvgl",     "10", "LVGL 图形界面", "Light and Versatile GUI", "#F43F5E", "#330A16"),
]

# 复用/转换的源图 -> 目标文件名（同章节目录下）
REUSE = {
    "gpio": [
        (r"1.GPIO\STM32F4xx GPIO内部结构图.png", "gpio-internal-structure.png"),
        (r"1.GPIO\STM32后缀含义.bmp", "stm32-suffix.png"),
    ],
    "interrupt": [
        (r"2.中断\STM32F4xx中断管理总概述图.tif", "nvic-overview.png"),
        (r"2.中断\STM32F4xx外部中断处理逻辑图.png", "exti-logic.png"),
    ],
    "timer": [
        (r"3.定时器\定时器工作原理.png", "timer-working.png"),
        (r"3.定时器\时钟滴答定时器.png", "systick.png"),
        (r"3.定时器\US100超声波接线.png", "us100-wiring.png"),
    ],
    "adc-dac": [
        (r"5.ADC-DAC\ADC工作原理.bmp", "adc-working.png"),
        (r"5.ADC-DAC\ADC123 IO通道分布图.bmp", "adc-io-channels.png"),
        (r"5.ADC-DAC\规则转换序列控制寄存器.bmp", "adc-regular-seq.png"),
        (r"5.ADC-DAC\注入转换序列控制寄存器.bmp", "adc-injected-seq.png"),
        (r"5.ADC-DAC\8位DAC工作原理.png", "dac-working.png"),
    ],
    "iic": [
        (r"6.IIC\IIC时序图.png", "iic-timing.png"),
        (r"6.IIC\I2C1总线.png", "i2c-bus.png"),
        (r"6.IIC\STM32F4xx_IIC控制器框图.png", "i2c-controller.png"),
        (r"6.IIC\7bit主发时序.png", "iic-master-tx.png"),
        (r"6.IIC\7bit主收时序.png", "iic-master-rx.png"),
    ],
    "spi": [
        (r"7.SPI\SPI接线方式.png", "spi-wiring.png"),
        (r"7.SPI\SPI控制器.png", "spi-controller.png"),
        (r"7.SPI\W25Q128_写页数据.bmp", "w25q128-page-program.png"),
        (r"7.SPI\W25Q128_扇区擦除.bmp", "w25q128-sector-erase.png"),
    ],
    "can": [
        (r"8.CAN\差分信号.png", "can-differential.png"),
        (r"8.CAN\段各自的作用.png", "can-bit-timing.png"),
    ],
}

MAX_W = 1100  # 转换后图片最大宽度


def hex2rgb(h):
    h = h.lstrip("#")
    return tuple(int(h[i:i + 2], 16) for i in (0, 2, 4))


def make_cover(path, num, title, subtitle, c1, c2):
    import math
    W, H = 1200, 630
    # 对角线性渐变
    yy, xx = np.mgrid[0:H, 0:W].astype(np.float32)
    t = (xx / W * 0.45 + yy / H * 0.55)
    t = np.clip(t, 0, 1)[..., None]
    top = np.array(hex2rgb(c1), dtype=np.float32)
    bot = np.array(hex2rgb(c2), dtype=np.float32)
    grad = top * (1 - t) + bot * t
    # 角落提亮，制造光感
    d = np.sqrt(((xx - W * 0.16) / W) ** 2 + ((yy - H * 0.12) / H) ** 2)
    glow = np.clip(1 - d * 1.7, 0, 1)[..., None] ** 2
    grad = grad + (top * 0.55) * glow
    grad = np.clip(grad, 0, 255).astype(np.uint8)
    img = Image.fromarray(grad, "RGB").convert("RGBA")

    # 所有装饰与文字画在透明 overlay 上，最后统一 alpha 合成（保证半透明正确）
    overlay = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    draw = ImageDraw.Draw(overlay)

    # 同心圆弧装饰
    cx, cy = W * 0.98, H * 0.02
    for r in range(120, 620, 46):
        draw.ellipse([cx - r, cy - r, cx + r, cy + r], outline=(255, 255, 255, 26), width=2)
    for r in [200, 320, 470]:
        draw.arc([cx - r, cy - r, cx + r, cy + r], start=110, end=235,
                 fill=hex2rgb_alpha(c1, 90), width=3)
    for ang in (128, 158, 196, 224):
        rr = 300
        px = cx + rr * math.cos(math.radians(ang))
        py = cy + rr * math.sin(math.radians(ang))
        draw.ellipse([px - 6, py - 6, px + 6, py + 6], fill=hex2rgb_alpha(c1, 210))

    # 右上角大号章节号（半透明水印）
    f_num = ImageFont.truetype(FONT_BOLD, 250)
    nw = draw.textbbox((0, 0), num, font=f_num)[2]
    draw.text((W - 70 - nw, -40), num, font=f_num, fill=(255, 255, 255, 46))

    # 顶部标签胶囊（深色半透明底 + 白字）
    f_tag = ImageFont.truetype(FONT_REG, 30)
    tag = "STM32F4 · 第四阶段 · 嵌入式系统"
    tw = draw.textbbox((0, 0), tag, font=f_tag)[2]
    pad = 20
    draw.rounded_rectangle([90, 74, 90 + tw + pad * 2, 74 + 30 + pad * 1.2],
                           radius=18, fill=(10, 12, 24, 90))
    draw.text((90 + pad, 74 + 8), tag, font=f_tag, fill=(255, 255, 255, 240))

    # 主标题（自适应字号）
    fs = 84
    while fs > 40:
        f_title = ImageFont.truetype(FONT_BOLD, fs)
        if draw.textbbox((0, 0), title, font=f_title)[2] <= 1000:
            break
        fs -= 4
    draw.text((90, 250), title, font=f_title, fill=(255, 255, 255, 255))

    # 副标题
    f_sub = ImageFont.truetype(FONT_REG, 40)
    draw.text((90, 384), subtitle, font=f_sub, fill=(226, 232, 240, 230))

    # 底部装饰线与文字
    draw.line([90, 520, 90 + 200, 520], fill=hex2rgb(c1), width=5)
    f_bt = ImageFont.truetype(FONT_REG, 26)
    draw.text((90, 545), "KevinZ · 嵌入式学习笔记", font=f_bt, fill=(203, 213, 225, 210))

    img = Image.alpha_composite(img, overlay)
    img.convert("RGB").save(path, "JPEG", quality=90)


def hex2rgb_alpha(h, a):
    r, g, b = hex2rgb(h)
    return (r, g, b, a)


def process_reuse(slug, src_rel, dst_name):
    s = SRC / src_rel
    d = BASE / slug / dst_name
    im = Image.open(s)
    im = im.convert("RGBA") if im.mode == "P" else im.convert("RGB")
    if im.width > MAX_W:
        h = int(im.height * MAX_W / im.width)
        im = im.resize((MAX_W, h), Image.LANCZOS)
    im.convert("RGB").save(d, "PNG", optimize=True)
    return d


def main():
    for slug, *_ in CHAPTERS:
        (BASE / slug).mkdir(parents=True, exist_ok=True)
    for slug, num, title, subtitle, c1, c2 in CHAPTERS:
        make_cover(BASE / slug / "cover.jpg", num, title, subtitle, c1, c2)
        print("cover:", slug, "ok")
    for slug, lst in REUSE.items():
        for src_rel, dst_name in lst:
            p = process_reuse(slug, src_rel, dst_name)
            print("img:", slug, p.name, p.stat().st_size)


if __name__ == "__main__":
    main()