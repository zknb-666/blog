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

CPU 怎么知道该去执行哪一个中断服务函数？靠**异常编号、外设 IRQ 编号和向量表**共同完成。向量表首项并不是 ISR，而是初始主栈指针 MSP；第二项才是 Reset_Handler：

| 向量表偏移 | 内容 |
| --- | --- |
| 0x00 | 初始 MSP，不是函数地址 |
| 0x04 | Reset_Handler |
| ... | NMI、HardFault 等内核异常 |
| `(16 + IRQn) × 4` | 外设 IRQ 对应的服务函数地址 |

STM32F407 的 `EXTI0_IRQn = 6`，因此 EXTI0 的向量下标是 `16 + 6 = 22`，相对向量表基址的偏移为 **0x58**，不是 `Vectors[6]`。启动文件把服务函数名放到这些固定位置，CPU 才能在异常发生时自动取向量并跳转；修改向量表基址时也要保证对齐和映射正确。

中断与普通函数的区别：普通函数是**用户主动调用**、可传参可收返回值；中断服务函数是 **CPU 被动调用**，可能在任意时刻触发，所以它要尽量短小、不能阻塞。

整体通路如下图：

![中断响应通路](/images/posts/20261227/interrupt/interrupt-flow.svg)

*图：中断从产生到响应的通路，中断编号作为向量表下标*

## 三、STM32 的中断管理：中断源与 NVIC

一次中断从产生到被响应，会经过“中断源”和“NVIC”两级：

![中断管理总概述](/images/posts/20261227/interrupt/nvic-overview.png)

*图：STM32F4xx 中断管理总概述*

- **中断源**：产生中断的设备。设备要能产生中断，必须有一根中断请求线（IRQ Line）连到 NVIC。中断源可以自己**屏蔽/使能**中断。
- **NVIC**：嵌套向量中断控制器，管理内核异常和外部中断。STM32F405/407 有 **82 个可屏蔽中断通道**和 16 级可编程优先级。NVIC 收到外设请求后，也可以通过 ENABLE/DISABLE 决定是否上报给 CPU。

## 四、外部中断 EXTI

STM32F407 的 EXTI 有 23 条线，记为 EXTI0 ~ EXTI22，但并非全部来自 GPIO：**EXTI0~15 对应 GPIO**，EXTI16~22 则连接 PVD、RTC Alarm、USB FS、Ethernet、USB HS、RTC 时间戳/侵入和 RTC 唤醒等内部事件。

对 GPIO 而言，EXTI0 的来源是所有编号为 0 的引脚（PA0/PB0/.../PI0），EXTI1 来自所有编号为 1 的引脚，依此类推。所以同一时刻，EXTI0 只能在 PA0、PB0…… 中选一个作为来源——这就靠 SYSCFG 来连线选择。EXTI 的 pending 位采用**写 1 清除**；使用事件模式而非中断模式时，不应照搬中断 pending 的处理方式。SWIER 还允许软件触发，适合在不按按键的情况下验证 ISR 链路。

外部中断的处理逻辑图：

![外部中断处理逻辑](/images/posts/20261227/interrupt/exti-logic.png)

*图：STM32F4xx 外部中断处理逻辑*

## 五、固件库实现外部中断

以“KEY1 → PA0 → EXTI0”为例，配置分四步。

### 1. 配置 GPIO（输入）

```c
RCC_AHB1PeriphClockCmd(RCC_AHB1Periph_GPIOA, ENABLE);
GPIO_InitTypeDef g;
GPIO_StructInit(&g);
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

优先级分组必须在整个工程中统一规划，通常在程序开头配置一次。本例使用 Group 2，再设置各占 2 bit 的抢占与子优先级：

```c
NVIC_PriorityGroupConfig(NVIC_PriorityGroup_2);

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
volatile uint8_t key0_event;

void EXTI0_IRQHandler(void)
{
    if (EXTI_GetITStatus(EXTI_Line0) == SET)
    {
        EXTI_ClearITPendingBit(EXTI_Line0);   // 写 1 清除 pending
        key0_event = 1;                       // ISR 只通知，不做延时去抖
    }
}

// 主循环中完成去抖和实际业务
if (key0_event)
{
    key0_event = 0;
    delay_ms(20);
    if (GPIO_ReadInputDataBit(GPIOA, GPIO_Pin_0) == 1)
        GPIO_ToggleBits(GPIOF, GPIO_Pin_9);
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

## 七、实验与故障排查

1. **先用 SWIER 软件触发**：不依赖按键和接线即可验证向量表、服务函数名和 NVIC 配置。
2. **再接真实按键**：用示波器或逻辑分析仪观察触点抖动，对照“ISR 延时去抖”和“ISR 置标志、主循环去抖”两种写法，推荐后者。
3. **反复进 ISR**：检查 pending 是否写 1 清除、服务函数名是否与启动文件完全一致，以及是否选错边沿。
4. **多线共用入口**：EXTI9_5 和 EXTI15_10 中必须逐线检查并清除对应 pending，不能处理完一条就直接退出。
5. **优先级异常**：确认整个工程只使用一种优先级分组，并区分抢占优先级与子优先级。

## 小结

- 中断解决了轮询浪费 CPU、响应慢的问题，是“事件驱动”的核心。
- 向量表首项是初始 MSP；外设向量下标为 `IRQn+16`，EXTI0 的偏移为 0x58。
- GPIO 外部中断配置四步：GPIO → SYSCFG → EXTI → NVIC，最后写 ISR 并清 pending。
- ISR 应短小、不阻塞；按键去抖和复杂业务放到主循环或任务中。

下一篇讲 **定时器**——单片机里最常用、也最强大的外设之一。