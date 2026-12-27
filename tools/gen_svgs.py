# -*- coding: utf-8 -*-
"""生成第四阶段系列文章的自绘矢量示意图（SVG）。"""
from pathlib import Path

BASE = Path(r"C:\Users\28654\Desktop\12\blog\images\posts\20261227")

ACC = {
    "overview": "#6366F1", "gpio": "#10B981", "interrupt": "#EF4444",
    "timer": "#3B82F6", "uart": "#8B5CF6", "adc-dac": "#06B6D4",
    "iic": "#22C55E", "spi": "#EC4899", "can": "#F59E0B",
    "ucosiii": "#6366F1", "lvgl": "#F43F5E",
}
BG = "#F8FAFC"; CARD = "#FFFFFF"; BORDER = "#CBD5E1"
TXT = "#0F172A"; SUB = "#475569"
FONT = "'Segoe UI','Microsoft YaHei','PingFang SC',sans-serif"


def esc(s):
    return s.replace("&", "&amp;").replace("<", "&lt;").replace(">", "&gt;")


def txt(x, y, s, fs=16, color=None, anchor="middle", weight="400"):
    color = color or TXT
    return (f'<text x="{x}" y="{y}" text-anchor="{anchor}" dominant-baseline="middle" '
            f'font-size="{fs}" font-weight="{weight}" fill="{color}">{esc(s)}</text>')


def box(x, y, w, h, lines, accent=None, fill=None, stroke=None, fs=17, rx=12, bold=False):
    fill = fill or CARD; stroke = stroke or BORDER
    if isinstance(lines, str):
        lines = [lines]
    out = [f'<rect x="{x}" y="{y}" width="{w}" height="{h}" rx="{rx}" fill="{fill}" '
           f'stroke="{stroke}" stroke-width="1.5"/>']
    n = len(lines); lh = fs * 1.38; total = n * lh
    sy = y + h / 2 - total / 2 + lh / 2
    for i, t in enumerate(lines):
        wt = "700" if (bold and i == 0) else ("600" if i == 0 else "400")
        col = accent if (i == 0 and accent) else TXT
        out.append(txt(x + w / 2, sy + i * lh, t, fs, col, weight=wt))
    return "".join(out)


def card(x, y, w, h, title, items, accent, fs=16):
    out = [f'<rect x="{x}" y="{y}" width="{w}" height="{h}" rx="12" fill="{CARD}" '
           f'stroke="{BORDER}" stroke-width="1.5"/>']
    out.append(f'<path d="M{x+12},{y} h{w-24} a12,12 0 0 1 12,12 v28 h-{w} v-28 a12,12 0 0 1 12,-12 z" fill="{accent}"/>')
    out.append(txt(x + w / 2, y + 21, title, 17, "#FFFFFF", weight="700"))
    sy = y + 62
    for it in items:
        out.append(f'<circle cx="{x+20}" cy="{sy-5}" r="3.2" fill="{accent}"/>')
        out.append(txt(x + 32, sy, it, fs, TXT, anchor="start", weight="400"))
        sy += 32
    return "".join(out)


def arrow(x1, y1, x2, y2, color=None, dash=False, w=2):
    color = color or SUB
    d = ' stroke-dasharray="6 5"' if dash else ''
    return (f'<line x1="{x1}" y1="{y1}" x2="{x2}" y2="{y2}" stroke="{color}" '
            f'stroke-width="{w}"{d} marker-end="url(#arw)"/>')


def wrap(w, h, accent, title, body):
    return (f'<svg xmlns="http://www.w3.org/2000/svg" width="{w}" height="{h}" '
            f'viewBox="0 0 {w} {h}" font-family="{FONT}">'
            f'<defs><marker id="arw" markerWidth="9" markerHeight="9" refX="7" refY="3" '
            f'orient="auto" markerUnits="strokeWidth"><path d="M0,0 L7,3 L0,6 Z" fill="{SUB}"/>'
            f'</marker></defs>'
            f'<rect x="0" y="0" width="{w}" height="{h}" rx="14" fill="{BG}"/>'
            f'<rect x="24" y="24" width="6" height="30" rx="3" fill="{accent}"/>'
            + txt(42, 39, title, 20, accent, "start", "700") + body + '</svg>\n')


# ---------- 各图 ----------
def overview_map():
    a = ACC["overview"]; w, h = 940, 360
    stages = [
        ("01 基础", ["数模电 · GPIO"]),
        ("02 外设", ["中断 · 定时器", "串口 · ADC/DAC"]),
        ("03 通信", ["I2C · SPI · CAN"]),
        ("04 系统", ["RTOS / LiteOS"]),
        ("05 GUI", ["LVGL"]),
    ]
    b = []
    xs = [30, 213, 396, 579, 762]; cw = 150; y = 130; ch = 110
    for i, (t1, det) in enumerate(stages):
        b.append(box(xs[i], y, cw, ch, [t1] + det, a, fs=14, bold=True))
        if i < len(stages) - 1:
            b.append(arrow(xs[i] + cw + 3, y + ch / 2, xs[i] + cw + 30, y + ch / 2, a))
    b.append(txt(w / 2, 305, "学习路线：先建立硬件与寄存器心智 → 掌握外设 → 打通通信 → 引入 RTOS 与 GUI",
                 fs=15, color=SUB))
    return wrap(w, h, a, "第四阶段 · STM32F4 嵌入式学习路线", "".join(b))


def gpio_modes():
    a = ACC["gpio"]; w, h = 860, 400
    b = [box(300, 30, 260, 56, "GPIO 通用输入输出引脚", a, fs=18, bold=True)]
    b.append(card(40, 150, 250, 210, "输入 Input",
                  ["悬浮输入 Floating", "上拉输入 Pull-up", "下拉输入 Pull-down", "模拟输入 Analog"], a, fs=15))
    b.append(card(305, 150, 250, 170, "输出 Output",
                  ["推挽输出 Push-Pull", "开漏输出 Open-Drain"], a, fs=15))
    b.append(card(570, 150, 250, 170, "复用 AF",
                  ["复用为外设功能口线", "最多 16 种 AF0~AF15"], a, fs=15))
    b.append(arrow(400, 86, 165, 148, a))
    b.append(arrow(430, 86, 430, 148, a))
    b.append(arrow(470, 86, 695, 148, a))
    return wrap(w, h, a, "GPIO 引脚工作模式分类", "".join(b))


def interrupt_flow():
    a = ACC["interrupt"]; w, h = 960, 320
    b = []
    xs = [25, 210, 395, 580, 765]; cw = 150; y = 120; ch = 84
    names = [("中断源", "外设 / EXTI"), ("NVIC", "中断控制器"), ("CPU", "内核"),
             ("中断向量表", "函数地址数组"), ("中断服务函数", "xxx_IRQHandler")]
    for i, (t1, t2) in enumerate(names):
        b.append(box(xs[i], y, cw, ch, [t1, t2], a, fs=15, bold=True))
        if i < len(names) - 1:
            b.append(arrow(xs[i] + cw + 2, y + ch / 2, xs[i] + cw + 33, y + ch / 2, a))
    b.append(txt(w / 2, 260, "中断编号 = 中断向量表的下标 → CPU 据编号查表跳转到对应中断服务函数", fs=15, color=SUB))
    return wrap(w, h, a, "中断从产生到响应的通路（Cortex-M4）", "".join(b))


def timer_base():
    a = ACC["timer"]; w, h = 940, 400
    b = []
    y = 96; ch = 72
    specs = [(40, 130, ["Fin", "时钟输入"]), (200, 150, ["PSC", "预分频器"]),
             (390, 150, ["CNT", "计数器"]), (580, 150, ["ARR", "重装载 N"]),
             (770, 130, ["溢出", "中断 / 事件"])]
    for x, cw, ls in specs:
        b.append(box(x, y, cw, ch, ls, a, fs=16, bold=True))
        if x != 770:
            pass
    b.append(arrow(170, y + ch / 2, 198, y + ch / 2, a))
    b.append(arrow(350, y + ch / 2, 388, y + ch / 2, a))
    b.append(arrow(540, y + ch / 2, 578, y + ch / 2, a))
    b.append(arrow(730, y + ch / 2, 768, y + ch / 2, a))
    # 重装载回路
    b.append(f'<path d="M655,168 v40 h-395 v-40" fill="none" stroke="{SUB}" stroke-width="2" '
             f'stroke-dasharray="6 5" marker-end="url(#arw)"/>')
    b.append(txt(455, 196, "重装载（CNT 计到 N 后归零重新计数）", 14, SUB))
    # 公式卡
    b.append(f'<rect x="230" y="250" width="480" height="118" rx="12" fill="{CARD}" stroke="{BORDER}" stroke-width="1.5"/>')
    b.append(txt(470, 278, "Fcnt = Fin / (PSC + 1)      Tcnt = 1 / Fcnt", 16, TXT, weight="600"))
    b.append(txt(470, 312, "定时时长 = (N + 1) × Tcnt", 18, a, weight="700"))
    b.append(txt(470, 344, "N 为自动重装载值，计数次数为 N+1", 14, SUB))
    return wrap(w, h, a, "定时器时基单元：PSC · CNT · ARR", "".join(b))


def uart_frame():
    a = ACC["uart"]; w, h = 960, 320
    b = []
    # 位格
    cells = [("空闲", "1", "#E2F5EA", 90), ("起始", "0", "#FDE2E2", 78)]
    for i in range(8):
        cells.append((f"D{i}", "x", "#EEF0FF", 60))
    cells.append(("校验", "P", "#FEF4DE", 78))
    cells.append(("停止", "1", "#E2F5EA", 92))
    x = 40; y = 130; ch = 66
    for name, val, fill, cw in cells:
        b.append(f'<rect x="{x}" y="{y}" width="{cw}" height="{ch}" fill="{fill}" stroke="{BORDER}" stroke-width="1.2"/>')
        b.append(txt(x + cw / 2, y + 22, name, 14, SUB, weight="600"))
        b.append(txt(x + cw / 2, y + 46, val, 16, TXT, weight="700"))
        x += cw
    b.append(f'<path d="M40,120 h{ x-40 }" fill="none" stroke="{a}" stroke-width="2"/>')
    b.append(arrow(40, 120, 40, 60, a)); b.append(arrow(x, 120, x, 60, a))
    b.append(txt((40 + x) / 2, 48, "1 帧 = 起始位 + 8~9 数据位 + 0/1 校验位 + 0.5~2 停止位", 16, a, weight="600"))
    b.append(txt(w / 2, 250, "数据线空闲保持高电平；数据位先发最低位（LSB），最后发最高位（MSB）", 15, SUB))
    b.append(txt(w / 2, 280, "UART = 帧格式 + 波特率（收发双方必须一致，常见 9600 / 115200）", 15, SUB))
    return wrap(w, h, a, "UART 一帧的数据格式", "".join(b))


def uart_physical():
    a = ACC["uart"]; w, h = 940, 340
    b = []
    cols = [30, 150, 320, 540, 720, 910]
    heads = ["类型", "信号", "线数 / 拓扑", "距离 @ 速率", "抗干扰"]
    rows = [
        ["TTL", "单端", "3 线 · 点对点", "< 1 m", "弱"],
        ["RS232", "单端", "3 线 · 点对点", "15 m @ 20 k", "弱（需转换）"],
        ["RS422", "差分", "4 线 · 单发多收", "1200 m @ 100 k", "强"],
        ["RS485", "差分", "2 线半双工 · 多点", "1200 m @ 100 k", "强"],
    ]
    hy = 78; rh = 50
    b.append(f'<rect x="30" y="{hy}" width="880" height="{rh}" rx="8" fill="{a}"/>')
    for i in range(5):
        b.append(txt((cols[i] + cols[i + 1]) / 2, hy + rh / 2, heads[i], 15, "#FFFFFF", weight="700"))
    for r, row in enumerate(rows):
        yy = hy + rh + r * rh
        fill = CARD if r % 2 == 0 else "#F1F5F9"
        b.append(f'<rect x="30" y="{yy}" width="880" height="{rh}" fill="{fill}" stroke="{BORDER}" stroke-width="1"/>')
        for i in range(5):
            col = a if i == 0 else TXT
            wt = "700" if i == 0 else "400"
            b.append(txt((cols[i] + cols[i + 1]) / 2, yy + rh / 2, row[i], 14, col, weight=wt))
    b.append(txt(w / 2, 322, "差分（RS422/485）抗共模干扰强、传得远；RS232 电平极性与 TTL 相反，必须电平转换", 14, SUB))
    return wrap(w, h, a, "同一 UART 帧，四种物理层标准对比", "".join(b))


def adc_convert():
    import math
    a = ACC["adc-dac"]; w, h = 900, 360
    b = []
    # 左：模拟波形
    lx, ly, lw, lh = 60, 90, 320, 190
    b.append(f'<rect x="{lx}" y="{ly}" width="{lw}" height="{lh}" rx="10" fill="{CARD}" stroke="{BORDER}"/>')
    b.append(f'<line x1="{lx}" y1="{ly+lh}" x2="{lx+lw}" y2="{ly+lh}" stroke="{BORDER}" stroke-width="1.5"/>')
    b.append(f'<line x1="{lx}" y1="{ly}" x2="{lx}" y2="{ly+lh}" stroke="{BORDER}" stroke-width="1.5"/>')
    pts = []
    for i in range(61):
        xx = lx + i * lw / 60
        yy = ly + lh * 0.55 - math.sin(i / 60 * 2 * math.pi) * lh * 0.32 - lh * 0.05
        pts.append(f"{xx:.1f},{yy:.1f}")
    b.append(f'<polyline points="{" ".join(pts)}" fill="none" stroke="{a}" stroke-width="2.5"/>')
    b.append(txt(lx + lw / 2, ly + 24, "模拟信号 0 ~ 3.3 V", 15, a, weight="600"))
    # 右：量化台阶
    rx = 500
    b.append(f'<rect x="{rx}" y="{ly}" width="{340}" height="{lh}" rx="10" fill="{CARD}" stroke="{BORDER}"/>')
    steps = [0.25, 0.55, 0.85, 0.6, 0.35, 0.65, 0.4]
    bw = 340 / len(steps)
    for i, v in enumerate(steps):
        hh = lh * 0.8 * v
        b.append(f'<rect x="{rx + i*bw + 6}" y="{ly + lh - hh}" width="{bw-12}" height="{hh}" fill="{a}" opacity="0.85"/>')
    b.append(txt(rx + 170, ly + 24, "12 bit 量化 → 0 ~ 4095", 15, a, weight="600"))
    # 公式
    b.append(f'<rect x="150" y="300" width="600" height="44" rx="10" fill="{CARD}" stroke="{BORDER}"/>')
    b.append(txt(450, 322, "转换结果 val 对应的电压：V = 3.3 V / 4096 × val      采样定理：fs > 2 × fmax", 15, TXT, weight="600"))
    return wrap(w, h, a, "ADC：模拟信号如何变成数字量", "".join(b))


def iic_protocol():
    a = ACC["iic"]; w, h = 960, 330
    b = []
    seq = [("START", a), ("从机地址 7bit + W", "#1E293B"), ("ACK", "#16A34A"),
           ("数据字节 8bit", "#1E293B"), ("ACK", "#16A34A"), ("STOP", a)]
    n = len(seq); cw = 130; gap = (880 - n * cw) / (n - 1); y = 110; ch = 64
    for i, (t, col) in enumerate(seq):
        x = 40 + i * (cw + gap)
        fill = "#FFFFFF"
        b.append(f'<rect x="{x}" y="{y}" width="{cw}" height="{ch}" rx="10" fill="{fill}" stroke="{col}" stroke-width="2"/>')
        b.append(txt(x + cw / 2, y + ch / 2, t, 14, col, weight="700"))
        if i < n - 1:
            b.append(arrow(x + cw + 3, y + ch / 2, x + cw + gap - 3, y + ch / 2, a))
    b.append(txt(w / 2, 216, "SCL 时钟线同步；SDA 数据线按 bit 传输（MSB 先发）；只有 SDA 一根数据线 → 半双工", 15, SUB))
    b.append(txt(w / 2, 250, "起始：SCL 为高时 SDA 由高变低      停止：SCL 为高时 SDA 由低变高", 15, SUB))
    b.append(txt(w / 2, 284, "应答 ACK：接收方在第 9 个时钟周期把 SDA 拉低", 15, SUB))
    return wrap(w, h, a, "I2C 一次“写”传输的时序流程", "".join(b))


def spi_modes():
    a = ACC["spi"]; w, h = 940, 470
    b = []
    modes = [("模式 0", 0, 0), ("模式 1", 0, 1), ("模式 2", 1, 0), ("模式 3", 1, 1)]
    x0, x1 = 300, 900
    rowH = 96
    for mi, (name, cpol, cpha) in enumerate(modes):
        yc = 100 + mi * rowH
        b.append(txt(150, yc, f"{name}  (CPOL={cpol}, CPHA={cpha})", 16, a, weight="700"))
        amp = 26
        yhi = yc - amp; ylo = yc + amp
        periods = 4; seg = (x1 - x0) / (periods * 2)
        level = yhi if cpol else ylo
        pts = [(x0, level)]
        edges = []
        x = x0
        for k in range(periods * 2):
            nx = x + seg
            pts.append((nx, level))
            level = ylo if level == yhi else yhi
            pts.append((nx, level))
            edges.append(nx)
            x = nx
        poly = " ".join(f"{px:.1f},{py:.1f}" for px, py in pts)
        b.append(f'<polyline points="{poly}" fill="none" stroke="{SUB}" stroke-width="2"/>')
        # 采样边沿
        sample_idx = range(0, len(edges), 2) if cpha == 0 else range(1, len(edges), 2)
        for si in sample_idx:
            if si < len(edges):
                ex = edges[si]
                b.append(f'<line x1="{ex}" y1="{yc-42}" x2="{ex}" y2="{yc+42}" stroke="{a}" stroke-width="1" stroke-dasharray="3 3"/>')
                b.append(f'<circle cx="{ex}" cy="{yc}" r="4" fill="{a}"/>')
        b.append(txt(x1 + 4, yc, "时序", 12, SUB, anchor="start"))
    b.append(txt(w / 2, 448, "CPOL 决定空闲电平；CPHA 决定在第一个还是第二个边沿采样 → 组合出 4 种模式（常用模式 0 / 模式 3）",
                 14, SUB))
    return wrap(w, h, a, "SPI 四种工作模式（CPOL / CPHA）", "".join(b))


def can_frame():
    a = ACC["can"]; w, h = 980, 300
    b = []
    fields = [
        ("SOF", "1", "#FDE2E2", 44), ("标识符 ID", "11", "#EEF0FF", 150),
        ("RTR", "1", "#EEF0FF", 46), ("IDE", "1", "#EEF0FF", 46), ("r0", "1", "#EEF0FF", 46),
        ("DLC", "4", "#FEF4DE", 66), ("数据", "0~8B", "#E2F5EA", 180),
        ("CRC", "15", "#E7F3FF", 108), ("ACK", "2", "#FEF4DE", 62), ("EOF", "7", "#F1F5F9", 106),
    ]
    x = 34; y = 120; ch = 66
    for name, val, fill, cw in fields:
        b.append(f'<rect x="{x}" y="{y}" width="{cw}" height="{ch}" fill="{fill}" stroke="{BORDER}" stroke-width="1.2"/>')
        b.append(txt(x + cw / 2, y + 22, name, 13, SUB, weight="700"))
        b.append(txt(x + cw / 2, y + 46, val, 15, TXT, weight="600"))
        x += cw
    total_right = x
    # 分段分组括号
    groups = [("仲裁段", 34 + 44, 34 + 44 + 150 + 46 + 46 + 46),
              ("控制段", 34 + 44 + 150 + 46 + 46 + 46, 34 + 44 + 150 + 46 + 46 + 46 + 66),
              ("数据段", None, None), ("CRC 段", None, None), ("应答段", None, None), ("帧结束", None, None)]
    def bracket(xa, xb, label, yy):
        b.append(f'<path d="M{xa},{yy} v-10 h{xb-xa} v10" fill="none" stroke="{a}" stroke-width="1.5"/>')
        b.append(txt((xa + xb) / 2, yy - 18, label, 13, a, weight="700"))
    bracket(34, 34 + 44 + 150 + 46 + 46 + 46, "仲裁段（ID 越小优先级越高）", y)
    bracket(34 + 44 + 150 + 46 + 46 + 46, 34 + 44 + 150 + 46 + 46 + 46 + 66, "控制段", y)
    xs = 34 + 44 + 150 + 46 + 46 + 46 + 66
    bracket(xs, xs + 180, "数据段", y)
    b.append(txt(w / 2, 250, "CAN 标准数据帧（11 位 ID）：显性 = 0，隐性 = 1；只有数据线 CAN_H / CAN_L，靠差分电压 + 位时序同步",
                 14, SUB))
    return wrap(w, h, a, "CAN 标准数据帧结构", "".join(b))


def ucosiii_states():
    a = ACC["ucosiii"]; w, h = 860, 440
    b = []
    b.append(box(40, 70, 160, 60, ["休眠态", "静止的代码"], a, fs=15, bold=True))
    b.append(box(320, 70, 160, 60, ["就绪态", "进入就绪队列"], a, fs=15, bold=True))
    b.append(box(600, 70, 160, 60, ["运行态", "占用 CPU"], a, fs=15, bold=True))
    b.append(box(320, 310, 160, 60, ["等待态", "等待事件/延时"], a, fs=15, bold=True))
    b.append(box(600, 310, 180, 60, ["中断服务态", "ISR"], a, fs=15, bold=True))
    b.append(arrow(202, 100, 318, 100, a)); b.append(txt(260, 86, "OSTaskCreate", 12, SUB))
    b.append(arrow(482, 100, 598, 100, a)); b.append(txt(540, 86, "调度·最高优先级", 12, SUB))
    b.append(arrow(640, 132, 440, 308, a)); b.append(txt(560, 225, "OSTimeDly / 等事件", 12, SUB))
    b.append(arrow(400, 308, 400, 132, a)); b.append(txt(430, 225, "事件发生唤醒", 12, SUB))
    b.append(arrow(680, 132, 680, 308, a)); b.append(txt(760, 220, "中断", 12, SUB))
    b.append(arrow(690, 308, 480, 108, a, dash=True)); b.append(txt(690, 250, "返回/被抢占", 12, SUB))
    b.append(txt(w / 2, 405, "UCOSIII 五种基本状态：休眠 · 就绪 · 运行 · 等待 · 中断服务", 15, SUB))
    return wrap(w, h, a, "UCOSIII 任务状态转换", "".join(b))


def ucosiii_mutex():
    a = ACC["ucosiii"]; w, h = 880, 360
    b = []
    b.append(box(340, 130, 200, 76, ["共享缓冲区", "共享资源"], a, fs=16, bold=True))
    b.append(box(40, 140, 190, 64, ["生产者 TaskA", "采集数据"], a, fs=15, bold=True))
    b.append(box(650, 140, 190, 64, ["消费者 TaskB", "处理数据"], a, fs=15, bold=True))
    b.append(box(360, 40, 160, 52, "互斥锁 Mutex", a, fs=15, bold=True))
    b.append(arrow(230, 172, 338, 168, a)); b.append(txt(285, 158, "写", 12, SUB))
    b.append(arrow(648, 168, 552, 168, a)); b.append(txt(600, 158, "读", 12, SUB))
    b.append(arrow(400, 92, 200, 138, a, dash=True))
    b.append(arrow(480, 92, 680, 138, a, dash=True))
    b.append(txt(w / 2, 250, "P 操作：获取锁（上锁）      V 操作：释放锁（解锁）", 16, a, weight="600"))
    b.append(txt(w / 2, 288, "ISR 不能做 P 操作（中断不可阻塞），否则可能死锁", 14, SUB))
    b.append(txt(w / 2, 318, "生产者-消费者同步：用事件标记组，有数据才唤醒消费者", 14, SUB))
    return wrap(w, h, a, "互斥锁与生产者-消费者", "".join(b))


def lvgl_object():
    a = ACC["lvgl"]; w, h = 860, 400
    b = []
    # 左：类层次
    b.append(txt(220, 66, "结构体实现“类”", 16, a, weight="700"))
    b.append(box(120, 90, 200, 52, "lv_obj_t（基类）", a, fs=16, bold=True))
    kids = ["lv_btn", "lv_label", "lv_slider", "lv_img"]
    kx = [40, 150, 260, 370]; ky = 200; kw = 96; kh = 44
    for i, k in enumerate(kids):
        b.append(box(kx[i], ky, kw, kh, k, a, fs=14, bold=True))
        b.append(arrow(220, 142, kx[i] + kw / 2, ky - 2, a))
    # 右：对象树
    b.append(txt(620, 66, "对象树（父子关系）", 16, a, weight="700"))
    b.append(f'<rect x="470" y="92" width="300" height="220" rx="12" fill="{CARD}" stroke="{BORDER}" stroke-width="1.5"/>')
    b.append(txt(620, 114, "screen", 14, SUB, weight="700"))
    b.append(f'<rect x="495" y="132" width="250" height="160" rx="10" fill="#F1F5F9" stroke="{BORDER}"/>')
    b.append(txt(620, 152, "container", 13, SUB, weight="700"))
    b.append(f'<rect x="520" y="168" width="200" height="100" rx="8" fill="{CARD}" stroke="{a}" stroke-width="1.5"/>')
    b.append(txt(620, 188, "button", 13, a, weight="700"))
    b.append(f'<rect x="545" y="206" width="150" height="44" rx="6" fill="#FEF2F4" stroke="{a}" stroke-width="1.2"/>')
    b.append(txt(620, 228, "label : \"Hello\"", 13, TXT, weight="600"))
    b.append(txt(w / 2, 356, "LVGL 用 lv_obj_t 抽象描述组件，实例化即为对象；对象以父子树组织，控制位置、样式与显示",
                 14, SUB))
    return wrap(w, h, a, "LVGL 面向对象思想与对象树", "".join(b))


DIAGRAMS = {
    "overview/learning-map.svg": overview_map,
    "gpio/gpio-modes.svg": gpio_modes,
    "interrupt/interrupt-flow.svg": interrupt_flow,
    "timer/timer-base.svg": timer_base,
    "uart/uart-frame.svg": uart_frame,
    "uart/uart-physical.svg": uart_physical,
    "adc-dac/adc-convert.svg": adc_convert,
    "iic/iic-protocol.svg": iic_protocol,
    "spi/spi-modes.svg": spi_modes,
    "can/can-frame.svg": can_frame,
    "ucosiii/task-states.svg": ucosiii_states,
    "ucosiii/mutex.svg": ucosiii_mutex,
    "lvgl/lvgl-object.svg": lvgl_object,
}


def main():
    for rel, fn in DIAGRAMS.items():
        p = BASE / rel
        p.parent.mkdir(parents=True, exist_ok=True)
        p.write_text(fn(), encoding="utf-8")
        print("svg:", rel)


if __name__ == "__main__":
    main()