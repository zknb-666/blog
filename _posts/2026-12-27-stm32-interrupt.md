---
title: "STM32 第四阶段（2）：中断机制与外部中断"
date: 2026-12-27 00:02:00 +0800
description: "从轮询的缺陷引出中断，讲清 Cortex-M4 的中断编号与向量表、NVIC 优先级，并用固件库完成外部中断按键实验。"
cover: /images/posts/20261227/interrupt/cover.jpg
categories:
  - 嵌入式开发
tags:
  - STM32
  - 中断
  - NVIC
  - EXTI
  - 第四阶段
---

## 一、为什么需要中断

先看一个最朴素的按键读取代码：

```c
while (1)
{
    if (KEY0 == 1) { /* 按键按下 */ }
    else           { /* 按键未按下 */ }
    // 主循环还要做别的事……
}
```

这种**轮询**方式天生有三个缺陷：

1. **浪费 CPU 资源**：CPU 不停去问“事件发生了吗”，大部分时候答案是“没有”。
2. **占用总线**：频繁读引脚/寄存器。
3. **响应不及时**：如果主循环里在忙别的事，按键可能被漏掉。

于是有了更好的办法：不让 CPU 主动去问，而是**事件发生后主动通知 CPU**——这就是中断。

> 中断的本质是“打断 CPU 正在执行的指令流，转去处理一件更紧急的事，处理完再回来”。它带来的收益是：CPU 绝大部分时间可以专注做正事，响应延迟也大幅降低。

## 二、Cortex-M4 的中断机制

当某个条件满足触发了中断，流程是：

```text
中断源产生中断请求 → NVIC（中断控制器）→ 通知 CPU → CPU 暂停当前工作 → 执行对应的中断服务函数 → 返回
```

CPU 怎么知道该去执行哪一个中断服务函数？靠两样东西：

1. **中断编号**：M4 给每个中断编了号，用来区分不同中断事件。
2. **中断向量表**：本质上是一个**函数指针数组**，里面存的是各个中断服务函数的地址，而**中断编号就是数组下标**。

中断向量表可以理解为：

```c
typedef void (*pFunc)(void);
pFunc Vectors[256];       // 函数指针数组
Vectors[0] = xxx_isr0;    // 下标即中断编号
Vectors[1] = xxx_isr1;
// ...
```

当编号为 x 的中断发生时，CPU 就去执行 `Vectors[x]`。这是中断能被“自动分发”的核心。

中断与普通函数的区别：普通函数是**用户主动调用**、可传参可收返回值；中断服务函数是 **CPU 被动调用**，可能在任意时刻触发，所以它要尽量短小、不能阻塞。

整体通路如下图：

![中断响应通路](/images/posts/20261227/interrupt/interrupt-flow.svg)

*图：中断从产生到响应的通路，中断编号作为向量表下标*

## 三、STM32 的中断管理：中断源与 NVIC

一次中断从产生到被响应，会经过“中断源”和“NVIC”两级：

![中断管理总概述](/images/posts/20261227/interrupt/nvic-overview.png)

*图：STM32F4xx 中断管理总概述*

- **中断源**：产生中断的设备。设备要能产生中断，必须有一根中断请求线（IRQ Line）连到 NVIC。中断源可以自己**屏蔽/使能**中断。
- **NVIC**：嵌套向量中断控制器，管理 M4 上所有中断和异常。它收到请求后，也可以选择 ENABLE/DISABLE，决定要不要上报给 CPU。

## 四、外部中断 EXTI

**外部中断（EXTI, EXTernal Interrupt）** 指由 GPIO 外部电路产生的中断。STM32F407 共有 23 个外部中断线，记为 EXTI0 ~ EXTI22。

关键规则：EXTI0 的来源是**所有编号为 0 的 GPIO 引脚**（PA0/PB0/.../PI0），EXTI1 来自所有编号为 1 的引脚，依此类推。所以同一时刻，EXTI0 只能在 PA0、PB0…… 中选一个作为来源——这就靠 SYSCFG 来连线选择。

外部中断的处理逻辑图：

![外部中断处理逻辑](/images/posts/20261227/interrupt/exti-logic.png)

*图：STM32F4xx 外部中断处理逻辑*

## 五、固件库实现外部中断

以“KEY1 → PA0 → EXTI0”为例，配置分四步。

### 1. 配置 GPIO（输入）

```c
RCC_AHB1PeriphClockCmd(RCC_AHB1Periph_GPIOA, ENABLE);
GPIO_InitTypeDef g;
g.GPIO_Pin  = GPIO_Pin_0;
g.GPIO_Mode = GPIO_Mode_IN;      // 输入
g.GPIO_PuPd = GPIO_PuPd_DOWN;    // 下拉（按键按下为高）
GPIO_Init(GPIOA, &g);
```

### 2. 配置 SYSCFG（把 EXTI 线连到引脚）

```c
RCC_APB2PeriphClockCmd(RCC_APB2Periph_SYSCFG, ENABLE);
SYSCFG_EXTILineConfig(EXTI_PortSourceGPIOA, EXTI_PinSource0);  // PA0 -> EXTI0
```

### 3. 配置 EXTI（触发方式）

```c
EXTI_InitTypeDef e;
e.EXTI_Line    = EXTI_Line0;
e.EXTI_Mode    = EXTI_Mode_Interrupt;      // 中断模式
e.EXTI_Trigger = EXTI_Trigger_Rising;      // 上升沿触发
e.EXTI_LineCmd = ENABLE;
EXTI_Init(&e);
```

### 4. 配置 NVIC（使能中断通道 + 优先级）

```c
NVIC_InitTypeDef n;
n.NVIC_IRQChannel = EXTI0_IRQn;            // 中断编号
n.NVIC_IRQChannelPreemptionPriority = 2;   // 抢占优先级
n.NVIC_IRQChannelSubPriority = 2;          // 子优先级
n.NVIC_IRQChannelCmd = ENABLE;
NVIC_Init(&n);
```

### 5. 编写中断服务函数

中断服务函数的名字是芯片启动文件里定义好的（命名规则一般是 `中断名_IRQHandler`）。对于 EXTI0 就是 `EXTI0_IRQHandler`。**处理完必须清除中断标志**，否则 CPU 会以为中断还没处理完：

```c
void EXTI0_IRQHandler(void)
{
    if (EXTI_GetITStatus(EXTI_Line0) == SET)   // 判断是 EXTI0 触发
    {
        GPIO_ToggleBits(GPIOF, GPIO_Pin_9);    // 翻转 LED
        EXTI_ClearITPendingBit(EXTI_Line0);    // 清中断标志
    }
}
```

> 注意：EXTI5~EXTI9 共用 `EXTI9_5_IRQHandler`，EXTI10~15 共用 `EXTI15_10_IRQHandler`。进入这类“共用”函数后，要先用 `EXTI_GetITStatus` 判断到底是哪一条线触发。

## 六、NVIC 优先级与分组

NVIC 给每个中断通道分配一个 4 bit 的优先级（0~15，**数字越小优先级越高**）。这 4 bit 又被拆成“抢占优先级”和“子优先级”两部分。拆分比例由**优先级分组**决定：

| 分组 | 抢占优先级位数 | 子优先级位数 |
| --- | --- | --- |
| Group 0 | 0 | 4 |
| Group 1 | 1 | 3 |
| Group 2 | 2 | 2 |
| Group 3 | 3 | 1 |
| Group 4 | 4 | 0 |

- **抢占优先级**：决定能否打断正在执行的中断（高抢占可打断低抢占）。
- **子优先级**：抢占相同的情况下，决定谁先执行，但**不能打断**。

优先级分组一般**只在程序开头配置一次**，随意改动可能导致意想不到的行为。也可以直接用 `NVIC_SetPriority(EXTI0_IRQn, 5)` 设置总优先级。

## 小结

- 中断解决了轮询浪费 CPU、响应慢的问题，是“事件驱动”的核心。
- 中断编号 = 向量表下标，CPU 依此自动跳到对应中断服务函数。
- 外部中断配置四步：GPIO → SYSCFG → EXTI → NVIC，最后写 ISR 并清标志。
- 中断服务函数要短小、不阻塞，并在退出前清除中断标志。

下一篇讲 **定时器**——单片机里最常用、也最强大的外设之一。