---
course_id: '013'
slug: embedded-controller-stm32
title: Embedded Controller Course ( STM32 )
category: Embedded Systems
duration: 2 months
summary: Program STM32 controllers, interface with sensors and integrate a real-time operating system.
availability: contact_to_confirm
fees:
- amount: 500000
  basis: course
  mode: Online Recording (Google Classroom) Class
---


### 00 Intro

1. `01 Introduction`

### 01 Keil Setup and Debugging tools

1. `01 Keil Setup`
2. `02 software pack install`
3. `03 create new project file`
4. `04 Debugging state`
5. `05 Flash & SRAM Memory`

### 02 Memory map

1. `01 memory map`
2. `02 Boot Process[ Optional ]`

### 03 Bus interface

1. `01 Bus Interface`
2. `02 Bus Interface`
3. `03 Bus Matrix`

### 04 Clock

1. `01 Clock Introduction`
2. `02 Understanding Clock`
3. `03 How to measure Clock`
4. `04 STM32F3 Discovery HSI SYSCLK measurement`
5. `05 Clock and Peripherals`
6. `06 clock example for GPIOA peripheral ( HAL Programming )`
7. `07 clock example for ADC peripheral ( Register Programming ) [ OPTIONAL ]`
8. `08 HSE as SYSCLK [ OPTIONAL ]`
9. `09 HSE as SYSCLK [ OPTIONAL ]`
10. `10 PLL as SYSCLK [ OPTIONAL ]`
11. `11 PLL as SYSCLK and Clock Output measured by Oscilloscope [ OPTIONAL ]`
12. `12 PLL code explains [ OPTIONAL ]`
13. `13 PLL as SYSCLK ( Register level explains ) [ OPTIONAL ]`

### 05 MCU Vector Table, Interrupt Design, NVIC, Interrupt Handling

1. `01 Understanding MCU Vector Table`
2. `02 Understanding MCU Vector Table Pratical`
3. `03 Understanding MCU Vector Table`
4. `04 Understanding EXTI Interrupt Design Intro`
5. `05 Understanding EXTI Interrupt Design GPIO( HAL )`
6. `06 MCU Interrupt Pending Register`
7. `07 MCU Interrupt Pending Register`
8. `08 MCU Interrupt ( Register Level Program ) [ Optional ]`

### 06 General

1. `01 Understanding MCU Specific header file`
2. `02 volatile part 1`
3. `03 volatile part 2`
4. `04 cubeIDE SWO printf`
5. `05 plot variables`

### 07 GPIO

#### 01 Output Input

1. `01 GPIO pins and port`
2. `02 GPIO behind the scene`
3. `03 GPIO Input Mode high impedance state`
4. `04 GPIO Input Mode pull up pull down state`
5. `05 GPIO Output Mode open drain state`
6. `06 GPIO Output Mode push pull state`
7. `07 Optmizing IO power consumption`
8. `08 GPIO programming structure`
9. `09 GPIO MODER Register`
10. `10 GPIO Output mode and speed registers`
11. `11 GPIO Output mode pull up down registers`
12. `12 GPIO clock`
13. `13 GPIO alternate function`
14. `14 HAL vs LL vs Register Programming`
15. `15 Learn from Reference manual`
16. `16 STM32F3 GPIO output ( Register Programming )`
17. `17 STM32F3 GPIO output ( HAL ) demo`
18. `18 ST YouTube Channel`
19. `19 1 GPIO output ( F3 Discovery with CubeMX )`
20. `19 2 GPIO output ( F4 Discovery and No CubeMX )`
21. `20 1 GPIO input ( F3 Discovery with CubeMX )`
22. `20 2 GPIO input ( F4 Discovery with No CubeMX )`

#### 02 Input Interrupt

1. `21 Exploring How peripherals interrupts the processor via NVIC`
2. `22 GPIO irq numbers`
3. `23 Vector table and IRQ handlers`
4. `24 EXTI Registers`
5. `25 GPIO Interrupt Testing F3 Discovery (with CubeMX)`
6. `26 GPIO Interrupt ( F4 Discovery without CubeMX )`
7. `27 GPIO Interrupt ( F4 Discovery with Register Level ) [ Optional ]`

### 08 Timer

#### 01 Counter Mode

1. `01 Timer Intro`
2. `02 Timer Types`
3. `03 Timer Availability ( Application Note )`
4. `04 Timer Availability Summary`
5. `05 Basic Timer`
6. `06 Timer Calculation`
7. `07 Timer Upcount HAL ( CubeMX )`
8. `08 Timer Upcount HAL ( without CubeMX ) [ Optional ]`
9. `09 Timer Registers ( Reference Manual Reading )`
10. `10 Timer Upcount Register Programming [ Optional ]`

#### 02 Input Capture

1. `01 Timer input Capture Inro`
2. `02 Timer input Capture How work`
3. `03 Timer input capture code init (with cubemx)`
4. `04 Timer input capture code config (with cubemx)`
5. `05 Timer input capture Live Class`

#### 03 Output Compare

1. `01 output compare Intro`
2. `02 output compare Exe`
3. `03 output compare Exe (with Cubemx)`
4. `04 output compare pulse calculation`
5. `05 Output Compare`

#### 04 PWM

1. `01 PWM Intro`
2. `02 PWM HAL ( with CUBEMX)`
3. `03 PWM loop ( with CUBEMX)`
4. `04 PWM four channels ( with CUBEMX)`
5. `05 PWM four channels LEDs`

#### 05 Encoder

1. `01 Rotary Encoder`

### 09 SPI

1. `01 SPI Introduction`
2. `02 SPI is cheap`
3. `03 SPI Polarity and Phase`
4. `04 SPI modes`
5. `05 SPI tx rx`
6. `06 SPI rx Interrupt`
7. `07 Pratical`
8. `08 SPI Accelerometer using BSP Library Part 1`
9. `09 SPI Accelerometer using BSP Library Part 2`
10. `10 SPI oled`
11. `11 SPI OLED PRATICAL`

### 10 UART

1. `01 UART USART Introduction`
2. `02 UART frame format, baud rate, syn bit`
3. `03 UART Priority bit`
4. `04 UART checking block diagram`
5. `05 UART Communication`
6. `06 UART Interrupt`
7. `07 MIT App Inventor for Android`
8. `08 UART for bluetooth`
9. `09 UART BLUETOOTH PRATICAL`

### 11 ADC

1. `01 ADC Intro`
2. `02 ADC single conversion`
3. `03 single conv continuous mode`
4. `04 single conv continuous mode IT`
5. `05 multi conv continuous mode DMA`
6. `06 Robot Controller Battery ADC Trigger from Timer`

### 12 DMA

#### 01 Intro

1. `01 DMA Intro`
2. `02 DMA ( Master and Slave communication )`
3. `03 DMA ( Masters , Slaves and Bus Matrix )`
4. `04 DMA ( Concurrent data transfer using ARM and DMA )`

#### 02 GPIO DMA

1. `01 DMA ( Exercise - polling and interrupt )`
2. `02 DMA ( LED Toggling - polling part 1 )`
3. `03 DMA ( LED Toggling - polling part 2 )`
4. `04 DMA ( LED Toggling - polling PRATICAL )`
5. `05 DMA ( LED Toggling - interrupt part 1 )`
6. `06 DMA ( LED Toggling - interrupt part 2 )`

#### 03 DMA Block Diagram

1. `01 Master and Slave ports of DMA`
2. `02 DMA Streams`
3. `03 DMA request mapping`
4. `04 DMA Arbiter`
5. `05 DMA Arbiter`
6. `06 FIFO`

### 13 CAN

#### 01 CAN Introduction

1. `01 CAN Introduction`
2. `02 CAN Features`
3. `03 CAN Summary of Features`
4. `04 What is CAN Node`
5. `05 CAN Differential Signaling`
6. `06 CAN Dominant and Recessive Signal State`

#### 02 CAN frame formats

1. `01 CAN message format`
2. `02 Standard CAN VS extended CAN`
3. `03 CAN RTR, Ack bit`
4. `04 ACK Summary`
5. `05 EOF, IFS and SOF`
6. `06 CAN Remote Frame`
7. `07 CAN bit wise arbitration`

#### 03 STM32 bxCAN

1. `01 STM32F4 CAN Introduction`
2. `02 STM32 bxCAN block diagram`
3. `03 STM32 bxCAN self test modes`
4. `04_2 STM32 bxCAN tx rx remap (  cubeMX  )`
5. `04 STM32 bxCAN bit timing project HAL (  cubeMX  )`
6. `05 STM32 bxCAN bit timing calculation HAL (  cubeMX  )`
7. `06 STM32 bxCAN loop back Init function HAL ( cubeMX )`
8. `07 STM32 bxCAN TX path`
9. `08 STM32 bxCAN loop back Mode TX function`
10. `09 STM32 bxCAN understanding operating modes`
11. `10_2 STM32 bxCAN MspInit function`
12. `10 STM32 bxCAN MspInit function`
13. `11 STM32 bxCAN loopback connection details`
14. `12 STM32 bxCAN loop back mode  Testing and Protocol decoding Pratical`
15. `13 STM32 bxCAN RX block diagram and acceptance filters`

#### 04 STM32 bxCAN Frame filtering

1. `01 STM32 bxCAN Understanding bxCAN acceptance filtering`
2. `02 STM32 bxCAN filtering data structures`
3. `03 STM32 bxCAN loop back mode  Coding RX function`
4. `04 STM32 bxCAN filter config implementation tx rx`

#### 05 STM32 bxCAN interrupts

1. `01 STM32 bxCAN Understanding Interrupt requests (IRQs)`
2. `02 STM32 bxCAN Interrupt HAL part 1`
3. `03 STM32 bxCAN Interrupt HAL part 2`
4. `04 STM32 bxCAN Interrupt Pratical`

#### 06 STM32 bxCAN normal mode

1. `01 bxCAN Normal mode Intro`
2. `02 bxCAN Normal mode Exercise Introduction`
3. `03 bxCAN Normal mode project setup ( CubeMX HAL )`
4. `04 bxCAN Normal mode CAN Code copy paste  ( HAL )`
5. `05 bxCAN Normal mode gpio code explain  ( HAL )`
6. `06 bxCAN Normal mode TX ( HAL )`
7. `07 bxCAN Normal mode TX check with Logic Analyzer`
8. `08 bxCAN Normal mode TX RX ACK or NACK`
9. `09 bxCAN Normal mode data frame tx rx (with pratical)`

##### RAW

1. `09 bxCAN Normal mode RX Implementation ( HAL )`
2. `10 bxCAN Normal mode functions Implementation ( HAL )`
3. `11 bxCAN Normal Mode 4 seconds timer Implementation ( HAL )`
4. `12 Exercise  CAN Normal Node Testing- Part-11`
5. `13 bxCAN Acceptance Filtering ( HAL )`

### 14 USB

1. `01 USB Create Project`
2. `02 USB Transmit`
3. `03 USB Transmit`
4. `04 USB TX RX`

### 15 IMU

#### 01 IMU basic

1. `01 cubeIDE SWO printf`
2. `02 plot variables`
3. `03 SPI theory`
4. `04 spi configuration for mpu9250 and icm20948`
5. `05 spi imu 9250 whoami`
6. `06 spi icm20948 whoami`
7. `07 register bank selection for icm20948`
8. `08_1 LIibrary copying ( Optional )`
9. `08_2  Library copying icm20948 ( Optional )`
10. `09 spi mpu gyro range`
11. `10 spi mpu accelero range`
12. `11 spi mpu9250 library  explanation`
13. `12 spi mpu9250 library create example  project`
14. `13 spi2 mpu9250 custom lib code part 1`
15. `14 spi2 mpu9250 custom lib code part 2`
16. `15 spi mpu magnetometer Introduction`
17. `16 mpu9250 magnetometer Initialization`
18. `17 mpu9250 magnetometer Initialization`
19. `18 Reading data from mpu9250 magnetometer`

#### 02 IMU data bias removal, normalization and scaling

1. `19 mpu 9250 remove gyro bias`
2. `20 mpu 9250 gyro calibrate`
3. `21 mpu 9250 magneto bias introduction`
4. `22 timer`
5. `23 magnetometer bias rmoval`
6. `24 Normalization and Scaling of IMU data`
7. `25 ARM MATH library installation`
8. `26 Library Integration`
9. `27 Notion of Frames ( Unperfect )`

### 80 Developer Guide

#### HAL Video Explains

1. `01 FW TIM9`
2. `10 FW TIM9 GPIO`

#### Register Level Video Explains

1. `01_developer_course_gpio_exti`

---
