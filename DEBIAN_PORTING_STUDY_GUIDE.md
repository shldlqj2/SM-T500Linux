# SM-T500 (`gta4lwifi`) 네이티브 Debian 13 (Trixie) 완전 자력 포팅 학습 가이드 & 원샷 프롬프트 회고

> **문서 목적**
> 1. **PART 1 ~ PART 3**: Samsung Galaxy Tab A7 10.4 (2020) Wi-Fi (`SM-T500` / `gta4lwifi`)에 **네이티브 Debian 13 (Trixie, `arm64`)**을 처음부터 끝까지 **AI 도움 없이 혼자 힘으로 포팅·최적화·디버깅**할 수 있도록, 3개의 실제 작업 로그와 최종 저장소 산출물을 바탕으로 원리·절차·명령어·패치·트러블슈팅을 교과서 수준으로 정리했습니다.
> 2. **PART 4**: 이와 별개로, 왜 실제 작업에서는 3개의 세션과 수십 번의 시행착오가 발생했는지 회고하고, **맨 처음 어떤 프롬프트를 줬어야 한 번에 지금의 완성본까지 도달할 수 있었는지** 구조화된 원샷 프롬프트를 제시합니다.

---

## 목차

- [0. 3개 세션 전체 타임라인 & 네이티브 포팅의 의미](#0-3개-세션-전체-타임라인--네이티브-포팅의-의미)
- [PART 1. 핵심 개념 & 전체 아키텍처](#part-1-핵심-개념--전체-아키텍처)
  - [1.1 SM-T500 하드웨어 & 파티션 맵](#11-sm-t500-하드웨어--파티션-맵)
  - [1.2 부팅 체인 완전 해부 (ABL → U-Boot → FIT → initramfs → systemd)](#12-부팅-체인-완전-해부)
  - [1.3 업스트림 오픈소스 생태계 지도](#13-업스트림-오픈소스-생태계-지도)
- [PART 2. 처음부터 끝까지 자력 포팅 실전 매뉴얼 (Step 0 ~ Step 10)](#part-2-처음부터-끝까지-자력-포팅-실전-매뉴얼-step-0--step-10)
  - [Step 0. 사전 정찰, 20개 파티션 백업 & 기기 고유 펌웨어 추출](#step-0-사전-정찰-20개-파티션-백업--기기-고유-펌웨어-추출)
  - [Step 1. 크로스 빌드 환경 구축 (WSL2 Ubuntu)](#step-1-크로스-빌드-환경-구축-wsl2-ubuntu)
  - [Step 2. 부트로더 빌드 (`u-boot-gta4l`)](#step-2-부트로더-빌드-u-boot-gta4l)
  - [Step 3. 커널 설정 최적화 & 3대 커스텀 패치 해부 (`7.2.0-debian-gta4l-perf2`)](#step-3-커널-설정-최적화--3대-커스텀-패치-해부)
  - [Step 4. Debian 13 RootFS, 시스템 오버레이, Initramfs & 이미지 패키징](#step-4-debian-13-rootfs-시스템-오버레이-initramfs--이미지-패키징)
  - [Step 5. 기기 플래싱 & 첫 네이티브 부팅 (Odin3 / Fastboot / SSH 직접 업데이트)](#step-5-기기-플래싱--첫-네이티브-부팅)
  - [Step 6. Wayland 데스크톱 (Labwc), 터치 보정, 한글 입력 & 멀티터치 제스처](#step-6-wayland-데스크톱-labwc-터치-보정-한글-입력--멀티터치-제스처)
  - [Step 7. GPU·영상 하드웨어 가속, 오디오, 블루투스 & ADSP 센서](#step-7-gpu영상-하드웨어-가속-오디오-블루투스--adsp-센서)
  - [Step 8. 시스템 성능 최적화 & 32GB 저장공간 확장 (Codex 검수 반영판)](#step-8-시스템-성능-최적화--32gb-저장공간-확장-codex-검수-반영판)
  - [Step 9. 24/7 홈서버 DPMS 화면 끄기 & PMI632 0mA 배터리 패스스루](#step-9-247-홈서버-dpms-화면-끄기--pmi632-0ma-배터리-패스스루)
  - [Step 10. 순정 Android 복구 & 하드웨어 한계 체크리스트](#step-10-순정-android-복구--하드웨어-한계-체크리스트)
- [PART 3. 실전 트러블슈팅 백과사전 (실제 장애 18선 & 자력 공부 로드맵)](#part-3-실전-트러블슈팅-백과사전)
- [PART 4. [별개] 원샷 프롬프트 회고 & 한 번에 완성본을 얻는 최초 프롬프트](#part-4-별개-원샷-프롬프트-회고--한-번에-완성본을-얻는-최초-프롬프트)

---

## 0. 3개 세션 전체 타임라인 & 네이티브 포팅의 의미

### 0.1 3개 세션이 실제로 흘러간 시간순 구조

세 로그는 순차적으로만 진행되지 않고, **메인 포팅(세션 1) 중간에 극한 최적화(세션 2)가 끼어들고, 다시 세션 1로 돌아가 배터리 패스스루를 얹은 뒤, 다음 날 Codex(세션 3)가 전체를 객관적으로 감사**하는 흐름으로 진행되었습니다.

| 순서 | 시각 (KST) | 세션 / 도구 | 핵심 작업 내용 | 주요 산출물 / 커밋 |
|---:|---|---|---|---|
| **1** | 2026-12-06 10:28 ~ 20:41 | **Session 1 (전반)**<br>`5815bc8b` (AGY + Orca 워커) | 정찰·20개 파티션 백업 → WSL2/U-Boot → Linux `7.2.0-debian-gta4l` 커널 + Himax 1K 패치 → Debian 13 RootFS/이미지 → Odin/Fastboot 플래싱 → 첫 부팅 → Labwc/Docker/PipeWire/ADSP → 터치 보정·한글 OSK·제스처·홈서버 DPMS·NTP·Firefox → **1차 광범위 최적화(Track A/B/C + QA)** | `eb86282` ~ `77e2500`<br>부팅 `152.4s → 31.7s` |
| **2** | 2026-12-06 20:50 ~ 22:25 | **Session 2**<br>`891aa7e8` (AGY Neon XHigh) | 1차 최적화의 잔여 병목·회귀 발굴 → mTHP, ZRAM 3GiB `lz4`, eMMC `none`, DNS 캐시, 4단계 발열 가드 → **`perf2` 커널(eMMC HS400ES+CQE, TCP BBR/FQ, HZ=300)** SSH 직접 플래싱 → `p73 super` `/mnt/data`(+5.2GiB) 확장 → Waybar 충전 와트 표시 | `7.2.0-debian-gta4l-perf2`<br>eMMC ~300 MB/s, 부팅 `22.8s` |
| **3** | 2026-12-06 23:08 ~ 12-07 00:08 | **Session 1 (후반)**<br>`5815bc8b` (AGY + Orca 워커) | 24/7 배터리 스웰링 방지 요구 → **`perf2` 트리 위에 PMI632 0mA 패스스루 커널 패치(`0003`)** + `gta4l-charge` 50–60% 가드 → P3 QA가 **100mA ICL 하락 버그** 적발 → ICL 1500mA 오버라이드 수정 후 재검증 통과 | `e80a5b9`<br>4코어 부하 시 배터리 `0.000 mA` |
| **4** | 2026-12-07 10:43 ~ 11:12 | **Session 3**<br>`rollout-12-07T10-42` (Codex) | Session 2 최적화의 **독립 객관 검수**: 과장된 배율(QD1 vs QD16 4.83× 등) vs 진짜 효과(eMMC 2×, mTHP 19.6×, LZ4 3.3×) 분리, 5개 결함 식별(`279` vs `283` 모듈 검사, 발열 가드 uclamp 덮어쓰기, `commit=60` 유실 위험 등) → **ext4 `commit=5` 실기·빌드스크립트 복원** | `build-rootfs-and-images.sh` 수정 (`commit=5`) |

### 0.2 "네이티브 Linux 포팅"이란 무엇인가?

Android에서 Termux/proot/chroot로 Debian을 돌리는 것과 **네이티브 포팅**은 차원이 다릅니다.

| 구분 | Termux / chroot (Android 위) | 네이티브 Debian 포팅 (본 프로젝트) |
|---|---|---|
| 커널 | Android 다운스트림 커널 (4.19 등, 구형) | **메인라인 기반 Linux 7.2 (`7.2.0-debian-gta4l-perf2`)** |
| PID 1 | Android `init` (`zygote`, SurfaceFlinger 공존) | **Debian `systemd` (`/sbin/init`) 단독 실행** |
| Docker / cgroup v2 | 불가 또는 심각한 제약 | **네이티브 `arm64` Docker/Podman 100% 지원** (overlay2, AppArmor, seccomp) |
| GPU / 디스플레이 | Android HAL 우회 (VirGL/Turnip 제한적) | **DRM/KMS + Wayland (Labwc) + Mesa Freedreno/Turnip 직접 구동** |
| RAM 효율 | Android OS가 1.5~2GB 상시 점유 | **GUI 포함 ~490 MiB 사용 / ~2.1 GiB 가용** (헤드리스 시 ~2.4 GiB) |

---

## PART 1. 핵심 개념 & 전체 아키텍처

혼자서 모바일 기기에 리눅스를 포팅할 때 가장 먼저 해야 할 일은 **"이 기기가 전원을 켜서 셸이 뜰 때까지 어떤 소프트웨어가 어떤 순서로 실행되며, 각 단계가 하드웨어와 어떻게 약속되어 있는가"**를 완벽히 이해하는 것입니다.

### 1.1 SM-T500 하드웨어 & 파티션 맵

#### 핵심 하드웨어 스펙 (실기기 정찰 기준)
- **모델 / 코드네임**: Samsung Galaxy Tab A7 10.4 (2020) Wi-Fi / `SM-T500` / `gta4lwifi`
- **SoC**: Qualcomm Snapdragon 662 (`SM6115` / `bengal`, 실기기 `soc_id=444`, 보드 `P85943DA1`)
  - CPU: LITTLE 4× Cortex-A53 (`cpu0–3`, 300 ~ 1,804.8 MHz) + BIG 4× Cortex-A73 (`cpu4–7`, 300 ~ 2,016 MHz)
  - GPU: Adreno 610 (`5900000.gpu`, 320 ~ 950 MHz) → Mesa `freedreno` (OpenGL 4.6 / GLES 3.2) + `Turnip` (Vulkan)
  - 영상 코덱: Qualcomm Venus (`5a00000.video-codec`, `/dev/video0`, 펌웨어 `6.0.49` → H.264/HEVC 디코드 전용)
- **메모리 / 스토리지**: 3 GB LPDDR4X (리눅스 가용 ~2.68 GiB) + 32 GB Samsung `DX68MB` eMMC 5.1 (실제 29.1 GiB, HS400ES + CQE 지원)
- **디스플레이 & 터치** *(개체별 패널 편차 주의!)*:
  - SM-T500은 생산 시기마다 **Novatek / Himax / FocalTech** 등 여러 패널·터치 조합이 섞여 있습니다.
  - 본 기기: `hx83102e_lide_hsd_video` (1200×2000 @ 60Hz, 세로 기준 180° 반전 장착) + **Himax HX83102E SPI TDDI 터치** (`Himax_firmware_lide_hsd.bin`).
  - *교훈*: 포팅 전에 **반드시 자신의 기기 `/proc/cmdline`의 `msm_drm.dsi_display0=` 값을 확인**해야 합니다.
- **무선 / 오디오 / 전원**:
  - Wi-Fi: WCN3990 (`ath10k_snoc`), Bluetooth: WCN3988 UART (`hci0`)
  - 오디오: 4× FourSemi `FS18xx` 스피커 앰프 (`fs1801.fsm`) + `WCD937x` 코덱 (SoundWire)
  - PMIC: `PM6125` + `PMI632` (QGauge 연료계 + SMB5 계열 충전기 + Type-C 듀얼롤, USB PD 미지원)

#### eMMC 80개 GPT 파티션 중 포팅에 관여하는 핵심 파티션
삼성 기기의 GPT 파티션 테이블(80개)은 **절대 임의로 재분할하지 않습니다.** GPT를 유지해야 나중에 언제든 다운로드 모드에서 Odin으로 순정 Android 12를 100% 복구할 수 있습니다.

| 파티션명 | 블록 노드 | 크기 | 순정 역할 | Debian 포팅에서의 역할 |
|---|---|---:|---|---|
| `abl` | `mmcblk0p12` | 4.0 MiB | 삼성/퀄컴 Android 부트로더 | **건드리지 않음** (부팅 1단계 + Download Mode 담당) |
| `modem` / `apnhlos` | `p36` / `p42` | 181 / 96 MiB | 퀄컴 DSP·Wi-Fi·GPU 펌웨어(FAT) | 백업 + 펌웨어 추출 원본 (읽기 전용 유지) |
| `persist` / `efs` / `sec_efs` | `p37` / `p64` / `p63` | 32 / 16 / 16 MiB | 기기 고유 센서 보정·MAC·EFS | **절대 수정 금지**, 최우선 백업 대상 |
| **`dtbo`** | **`mmcblk0p57`** | **24.0 MiB** | 안드로이드 DT 오버레이 20개 | **24 MiB 전체 `0x00` 빈 이미지로 덮어씀** (아래 1.2절 참조) |
| **`boot`** | **`mmcblk0p69`** | **96.0 MiB** | 안드로이드 부트 이미지 | **Android v2 `boot.img` (U-Boot + FIT[커널+initrd+DTB]) 플래싱** |
| `recovery` | `mmcblk0p70` | 98.8 MiB | 리커버리 | 건드리지 않음 (백업만) |
| `super` | `mmcblk0p73` | 5.3 GiB | Android 동적 파티션 (`system`/`vendor`) | 선택: Debian 정착 후 `ext4`로 포맷해 `/mnt/data` (+5.2 GiB) 활용 |
| **`userdata`** | **`mmcblk0p80`** | **21.9 GiB** | 안드로이드 사용자 데이터 | **Debian 13 루트 파일시스템 (`/` `ext4`, `PARTLABEL=userdata`) 플래싱** |

---

### 1.2 부팅 체인 완전 해부

Qualcomm/Samsung 부트로더(`ABL`)는 PC의 UEFI와 달리 **Android Boot Image v2 포맷**만 읽을 수 있고, 리눅스 배포판의 `/boot`나 `ext4`를 직접 읽지 못합니다. 그래서 **U-Boot를 Android `boot.img`의 커널 자리에 위장시켜 끼워 넣는 체인로딩(Chainloading)** 구조를 사용합니다.

```mermaid
flowchart TD
    A["1. Samsung ABL (mmcblk0p12)<br/>Android v2 boot.img 헤더 파싱"] -->|"kernel 슬롯 0x00008000 로드<br/>dtb 슬롯 0x01F00000 로드<br/>ramdisk 슬롯 0x20000000 로드"| B["2. U-Boot (u-boot-gta4l)<br/>ABL bootargs 계승 + 5초 메뉴 / 오프라인 충전 / fastboot"]
    B -->|"0. Boot Linux<br/>bootm $prevbl_initrd_start_addr"| C["3. Inline FIT 이미지 (ramdisk 슬롯 내부)<br/>kernel-1: Image.gz (0x80000000)<br/>ramdisk-1: initrd.img<br/>fdt-1: sm6115-samsung-gta4l.dtb"]
    C -->|"압축 해제 + cmdline 전달"| D["4. Linux 7.2 커널 + Debian initramfs<br/>내장 MMC/ext4 드라이버로 PARTLABEL=userdata 탐색"]
    D -->|"switch_root /dev/mmcblk0p80"| E["5. Debian 13 systemd (PID 1)<br/>네트워크·오디오·Labwc·24/7 가드 기동"]
```

#### 혼자 포팅할 때 반드시 이해해야 할 3가지 부팅 핵심 원리

1. **왜 `boot.img`의 `ramdisk` 슬롯 주소를 `0x20000000`으로 바꾸는가?**
   - 순정 Android의 ramdisk 주소(`0x02000000`)는 크기가 작은 초기 램디스크용이라, **Linux 커널(`12.8 MiB`) + Debian initramfs(`11.0 MiB`) + Linux DTB(`72 KiB`)를 하나로 묶은 FIT 이미지(`~24 MiB`)**를 넣으면 메모리 충돌이 납니다.
   - `build-bootimg.py`는 Android v2 헤더(`page_size=4096`, `header_v2`, `header_size=1660`)를 생성하면서:
     - `kernel` 슬롯 (`0x00008000`): `u-boot-nodtb.bin.gz` (~517 KiB)
     - `ramdisk` 슬롯 (`0x20000000`): SHA-256 해시가 포함된 **Inline FIT 이미지** (~24 MiB)
     - `dtb` 슬롯 (`0x01F00000`): U-Boot용 `sm6115-samsung-gta4l.dtb` (66 KiB)
   - U-Boot가 뜨면 ABL이 메모리에 올려 둔 FIT 위치(`$prevbl_initrd_start_addr`)를 그대로 `bootm`으로 실행합니다.

2. **왜 `dtbo` 파티션을 24 MiB 전체 `0x00`으로 밀어야 하는가?**
   - 삼성 `ABL`은 `boot`의 DTB를 읽은 뒤 `dtbo` 파티션(`mmcblk0p57`)에 들어 있는 안드로이드용 DT 오버레이(20개)를 자동 병합(overlay merge)하려 시도합니다.
   - 그런데 메인라인 U-Boot DTB에는 안드로이드 전용 `__symbols__` 노드가 없어서 병합에 실패하고, **ABL이 부팅을 거부하며 강제로 Download Mode로 떨어집니다.**
   - 해결책: 최초 1회 `25,165,824` 바이트(정확히 24 MiB) 전체가 `0x00`인 `dtbo.img`를 `boot.img`와 함께 Odin으로 플래싱하면 ABL이 오버레이를 건너뛰고 정상 부팅합니다. *(순정 복구 때는 `restore-stock-boot-dtbo.tar`로 원본 `boot`+`dtbo`를 되돌리면 됩니다.)*

3. **왜 U-Boot/Linux DTB에 비활성화(`disabled`)된 터치 더미 노드가 필요한가?**
   - ABL은 부팅 시 패널을 감지한 뒤 DTB에서 해당 터치 노드(`himax_ts@0`, `novatek@0`, `focaltech@0`)를 찾아 상태를 패치하려 합니다. 이 스텁 노드가 없으면 ABL이 실패할 수 있으므로 `u-boot-gta4l`과 `linux-gta4l` DTB는 해당 스텁과 `msm-id`(SM4250/SM6115)를 유지합니다. 또한 U-Boot는 ABL이 넘긴 `msm_drm.dsi_display0=...`와 `androidboot.serialno=...`를 커널 `bootargs`에 그대로 계승합니다.

---

### 1.3 업스트림 오픈소스 생태계 지도

모바일 리눅스 포팅은 맨땅에서 SoC 드라이버를 다 짜는 작업이 아닙니다. **커뮤니티(postmarketOS / LinuxForGta4l)가 메인라인화해 둔 커널·U-Boot를 정확히 파악하고, Debian 유저스페이스와 내 개체 하드웨어 차이를 메우는 것**이 핵심입니다.

| 구성 요소 | 업스트림 저장소 | 사용한 브랜치 / 커밋 | 역할 |
|---|---|---|---|
| **U-Boot** | `https://github.com/limonabisi/u-boot-gta4l.git` | `gta4l` (`bf3c643a`) | 체인로딩, 5초 부트메뉴, `fastboot`, PMI632 오프라인 충전 UI |
| **Linux 커널 7.2** | `https://github.com/limonabisi/linux-gta4l.git` | **`gta4l-7.2-clean`** (`65019bff`) | 메인라인 7.2 + SM6115/SM-T500 드라이버 (Himax, PMI632 wdog 포함!) |
| **pmaports 참조** | `https://github.com/limonabisi/pmaports-gta4l.git` | `main` (`9d3a2be`) | 커널 기본 `.config`, `hexagonrpcd` 패치, ALSA UCM2 참조 |
| **hexagonrpcd** | `https://github.com/linux-msm/hexagonrpc` | `da7a3742` | Qualcomm ADSP FastRPC 파일서버 (센서/레지스트리 제공) |
| **libssc / iio-sensor-proxy** | Debian 소스 타르볼 | `0.4.4` / `3.9` | ADSP SSC 조도 센서 연동 (Trixie 패키지 미포함/기능누락으로 직접 빌드) |
| **wvkbd** | `https://github.com/jjsullivan5196/wvkbd.git` | HEAD + 한글 패치 | Wayland 2벌식 한글 화상키보드 (`wvkbd-gta4l`) |

> **중요 체크포인트**: `linux-gta4l`의 기본 브랜치(`gta4l-7.2`)에는 Himax 터치 드라이버와 PMI632 워치독이 빠져 있습니다. **반드시 `gta4l-7.2-clean` 브랜치**를 기반으로 작업해야 합니다!

---

## PART 2. 처음부터 끝까지 자력 포팅 실전 매뉴얼 (Step 0 ~ Step 10)

이 파트는 실제 3개 세션의 최종 검증 결과를 **불필요한 시행착오 없이 한 번에 성공하는 최단 경로**로 재구성한 실전 매뉴얼입니다.

---

### Step 0. 사전 정찰, 20개 파티션 백업 & 기기 고유 펌웨어 추출

> **전제 조건**: SM-T500 부트로더 언락(`OEM LOCK : OFF (U)`), 삼성 순정 Android 12 (`T500XXS8CXG1`) + Magisk 루팅 완료, PC와 USB 연결(`adb devices` 인식), 순정 펌웨어(`OriginalOS/`)와 `Odin3 v3.14.1` 확보.

#### 0.1 내 기기 하드웨어 정찰 (ADB 루트 셸)
먼저 내 기기의 패널·SoC·부트로더 버전을 정확히 기록합니다.
```bash
adb shell "su -c 'cat /proc/cmdline'" | tr ' ' '\n' | grep -E 'dsi_display|board_id|bootloader|serialno|verifiedboot'
adb shell "su -c 'cat /sys/devices/soc0/soc_id; cat /sys/devices/soc0/machine'"
adb shell "su -c 'ls -l /dev/block/bootdevice/by-name/'"
```
여기서 확인할 핵심 3가지:
1. `msm_drm.dsi_display0=qcom,mdss_dsi_hx83102e_lide_hsd_video:` → 패널 및 터치 IC 종류 확인 (Himax / Novatek / FocalTech).
2. `soc_id`: `444` (ADSP 센서 레지스트리 호환성 검증에 필수).
3. `bootloader`: `T500XXS8CXG1` (보유한 `OriginalOS/` 순정 펌웨어와 일치하는지 확인).

#### 0.2 20개 핵심 파티션 백업 & 펌웨어 추출
이 저장소의 [backup-device.ps1](debian-gta4l/scripts/backup-device.ps1)가 하는 일을 원리 그대로 수행합니다:

1. **절대 잃어버리면 안 되는 20개 파티션 원본 덤프 (`dd`) 및 양측 SHA-256 대조**:
   - 대상: `boot`, `recovery`, `dtbo`, `vbmeta`, `vbmeta_samsung`, `efs`, `sec_efs`, `persist`, `apnhlos`, `modem`, `bluetooth`, `dsp`, `fsg`, `fsc`, `modemst1`, `modemst2`, `misc`, `metadata`, `param`, `steady` (총 ~653.8 MB).
   - **즉시 복구용 타르 생성**: 백업한 원본 `boot.img` + `dtbo.img`를 USTAR tar(`restore-stock-boot-dtbo.tar`)로 묶어 두면, 포팅 중 부팅이 안 돼도 Odin AP 슬롯에 이것만 밀면 **10초 만에 순정 Android로 복귀**할 수 있습니다.
2. **안드로이드 시스템에서 기기 고유 펌웨어(479개) 추출**:
   - 터치/스피커 (`/vendor/firmware/`): `Himax_firmware_*.bin` 등 터치 펌웨어 15종 + FourSemi 스피커 보정 파일 **`fs1801.fsm`** (7,076 B) → `debian-gta4l/firmware/lib/firmware/`
   - 퀄컴 서브시스템 (`/vendor/firmware_mnt/image` [= `apnhlos`] + `/vendor/firmware-modem` [= `modem`]): `a610_zap`, `adsp`, `cdsp`, `modem`, `venus`, `ipa_fws` (각 `.mdt`, `.bNN`, `.jsn` + `.mdt`와 동일한 내용의 `.mbn` 사본), `wlanmdsp.mbn`, `bdwlan.*` 37종 → `debian-gta4l/firmware/lib/firmware/qcom/sm6115/Samsung/gta4l/`
   - ADSP 센서 레지스트리 (`/mnt/vendor/persist/sensors`, `/vendor/etc/sensors`, `/vendor/dsp/{adsp,cdsp}`, `/sys/devices/soc0/*`): 313개 파일 → `debian-gta4l/firmware/usr/share/qcom/sm6115/Samsung/gta4l/`

> **왜 펌웨어를 직접 뽑아야 하나?**
> Debian의 `firmware-qcom-soc` / `firmware-atheros` 패키지에는 범용 펌웨어(`a630_sqe.fw`, `WCN3990/hw1.0/firmware-5.bin`)만 들어 있고, **삼성 SM-T500 전용 서명된 GPU ZAP(`a610_zap.mbn`), Venus(`venus.mbn`), ADSP, 터치 펌웨어, 스피커 보정(`fs1801.fsm`), Wi-Fi 보드 파일(`bdwlan`)**은 법적·서명 문제로 배포판에 포함되지 않습니다.

---

### Step 1. 크로스 빌드 환경 구축 (WSL2 Ubuntu)

Windows에서 직접 리눅스 커널과 `arm64` Debian ext4 루트파일시스템을 만들 수 없으므로 **WSL2 (Ubuntu 22.04 `<wsl-distro>`)의 네이티브 ext4 경로(`/root/sm-t500-build`)**에서 빌드합니다. *(주의: `/mnt/c/...` 위에서 커널 빌드나 `mmdebstrap`을 돌리면 권한·심볼릭링크·성능 문제가 터집니다!)*

[setup-wsl-env.sh](debian-gta4l/scripts/setup-wsl-env.sh)의 핵심 절차:

```bash
# 1. 크로스 컴파일러, QEMU arm64 에뮬레이션, 이미지/DTB/부트 도구 설치
sudo apt-get update
sudo apt-get install -y \
  build-essential bc bison flex libssl-dev libelf-dev libncurses-dev \
  gcc-aarch64-linux-gnu g++-aarch64-linux-gnu binutils-aarch64-linux-gnu \
  mmdebstrap qemu-user-static binfmt-support u-boot-tools device-tree-compiler \
  android-sdk-libsparse-utils e2fsprogs dosfstools mtools cpio gzip xz-utils \
  python3 python3-dev meson ninja-build pkg-config curl git rsync

# 2. WSL2 재시작 후에도 qemu-aarch64 binfmt가 안 풀리도록 systemd 순서 고정
sudo mkdir -p /etc/systemd/system/binfmt-support.service.d
cat <<'EOF' | sudo tee /etc/systemd/system/binfmt-support.service.d/after-systemd-binfmt.conf
[Unit]
After=systemd-binfmt.service
EOF
sudo systemctl daemon-reload
sudo systemctl restart binfmt-support

# 3. Ubuntu 22.04에는 Debian 13 (Trixie) 서명 키가 없으므로 공식 키링(2025.1) 수동 확보
mkdir -p /root/sm-t500-build/keyrings
curl -fL -o /tmp/debian-archive-keyring_2025.1_all.deb \
  http://deb.debian.org/debian/pool/main/d/debian-archive-keyring/debian-archive-keyring_2025.1_all.deb
dpkg-deb -x /tmp/debian-archive-keyring_2025.1_all.deb /tmp/dak-extract
cp /tmp/dak-extract/usr/share/keyrings/debian-archive-keyring.gpg /root/sm-t500-build/keyrings/

# 4. mmdebstrap 동작 사전 검증 (arm64 + Trixie 키링)
mmdebstrap --architectures=arm64 --variant=minbase --mode=root --simulate \
  --aptopt='APT::Sandbox::User "root"' \
  --keyring=/root/sm-t500-build/keyrings/debian-archive-keyring.gpg \
  trixie /dev/null "deb http://deb.debian.org/debian trixie main contrib non-free-firmware"
```

> **왜 `debootstrap` 대신 `mmdebstrap`을 쓰고 `APT::Sandbox::User "root"`를 주는가?**
> Ubuntu 22.04의 구형 `debootstrap`에는 `trixie` 스크립트가 없고, `mmdebstrap`도 기본 `_apt` 샌드박스 유저가 `/root/...` 하위의 키링 파일을 읽지 못해 GPG 검증이 실패합니다. 위 옵션으로 깔끔하게 해결됩니다.

---

### Step 2. 부트로더 빌드 (`u-boot-gta4l`)

[build-uboot.sh](debian-gta4l/scripts/build-uboot.sh)의 핵심 절차:

```bash
mkdir -p /root/sm-t500-build/uboot-src /root/sm-t500-build/uboot-out
git clone -b gta4l https://github.com/limonabisi/u-boot-gta4l.git /root/sm-t500-build/uboot-src
cd /root/sm-t500-build/uboot-src

# 1. Qualcomm 범용 U-Boot 설정 생성 (EFI 캡슐 도구는 호스트 의존성 제거 위해 끔)
make O=/root/sm-t500-build/uboot-out ARCH=arm CROSS_COMPILE=aarch64-linux-gnu- qcom_defconfig
./scripts/config --file /root/sm-t500-build/uboot-out/.config --disable TOOLS_MKEFICAPSULE
make O=/root/sm-t500-build/uboot-out ARCH=arm CROSS_COMPILE=aarch64-linux-gnu- olddefconfig

# 2. 빌드 및 gzip 압축 (Android boot.img kernel 슬롯용)
make O=/root/sm-t500-build/uboot-out ARCH=arm CROSS_COMPILE=aarch64-linux-gnu- -j"$(nproc)"
gzip -9 -k -f /root/sm-t500-build/uboot-out/u-boot-nodtb.bin
```

**확인해야 할 산출물 2개**:
- `u-boot-nodtb.bin.gz` (~517 KiB) → `boot.img`의 kernel 슬롯에 들어감
- `dts/upstream/src/arm64/qcom/sm6115-samsung-gta4l.dtb` (~66 KiB) → `boot.img`의 dtb 슬롯에 들어감

---

### Step 3. 커널 설정 최적화 & 3대 커스텀 패치 해부

이 단계가 **임베디드 리눅스 포팅의 꽃**입니다. 단순히 소스를 컴파일하는 게 아니라, **① 올바른 베이스 브랜치 선택 → ② 3가지 하드웨어/기능 패치 적용 → ③ Debian·Docker·3GB RAM·24/7 서버에 맞춘 `.config` 튜닝**을 수행합니다.

#### 3.1 커널 소스 준비 및 3대 커스텀 패치의 정확한 원리

```bash
git clone -b gta4l-7.2-clean https://github.com/limonabisi/linux-gta4l.git /root/sm-t500-build/linux-gta4l
cd /root/sm-t500-build/linux-gta4l
# 저장소의 3개 패치 순서대로 적용
git apply <REPO_DIR>/debian-gta4l/kernel/patches/0001-*.patch
git apply <REPO_DIR>/debian-gta4l/kernel/patches/0002-*.patch
git apply <REPO_DIR>/debian-gta4l/kernel/patches/0003-*.patch
```

각 패치가 **왜 필요했고 어떻게 동작하는지** 반드시 이해하고 넘어가세요:

##### 패치 0001: Himax HX83102E 1 KiB 펌웨어 헤더 지원 ([0001-...patch](debian-gta4l/kernel/patches/0001-Input-himax-hx83102e-spi-support-1K-header-firmware-.patch))
- **문제**: `drivers/input/touchscreen/himax-hx83102e-spi.c`는 펌웨어 내 파티션 테이블이 오프셋 **`0x10000`**에 있다고 하드코딩되어 있었습니다. 하지만 우리 기기의 `Himax_firmware_lide_hsd.bin`(128 KiB)은 앞부분에 **1 KiB(`0x400`) 맵코드 헤더**(16바이트 엔트리, 14번 바이트 매직 `0x87`, 16바이트 8비트 합계 `0`)가 붙어 있어 실제 테이블이 **`0x10400`**으로 밀려 있고 `0x10000`은 전부 `0x00`이었습니다. 이대로 부팅하면 `bad partition count 0 (-EINVAL)`로 터치가 영구 사망합니다.
- **해결**: `hx_fw_1k_entry_valid()` / `hx_fw_parse_1k_header()`를 추가해 1K 헤더의 맵코드(`0x00000a00` → `CFG_TABLE`, `0x10000100` → `FW_VER`, `0x10000600` → `CFG_VER`)를 파싱하고, 구형 펌웨어는 기존 `0x10000`으로 폴백하도록 수정. 실기기 첫 부팅에서 **193ms 만에 FW `8403` / CFG `0d06` 로드 성공!**

##### 패치 0002: eMMC 5.1 HS400 Enhanced Strobe + CQE 활성화 ([0002-...patch](debian-gta4l/kernel/patches/0002-arm64-dts-qcom-sm6115-samsung-gta4l-enable-eMMC-HS40.patch))
- **문제**: 기본 DTS의 `&sdhc_1`은 HS200(192 MHz SDR, ~144 MB/s)에 머물러 있었습니다. 하지만 내장된 Samsung `DX68MB` eMMC 5.1 칩은 **HS400 Enhanced Strobe(192 MHz DDR, 이론 400 MB/s) + Command Queue Engine(CQE, 큐 깊이 16)**을 하드웨어적으로 지원합니다.
- **해결**: 순정 Android `boot.img` + `dtbo.img`(index 13, `fragment@47`)를 역분석(decompile)해 **정확한 벤갈(SM6115) 실리콘 HSR 타이밍 상수**를 추출하여 `sm6115-samsung-gta4l.dts`에 이식:
  - `qcom,dll-config = <0x000f642c>;`
  - `qcom,ddr-config = <0x80040850>;` *(다른 칩셋 `agatti`의 `0x80040868`과 다르므로 반드시 순정 DTB 확인!)*
  - `mmc-hs400-1_8v`, `mmc-hs400-enhanced-strobe`, `supports-cqe`, `no-sd`, `no-sdio`
  - **전압 안전 주의**: `pm6125_l24a`(`vmmc`)를 정확히 순정 값인 **`2.960 V` (`<2960000>`)**로 고정! *(초기 테스트 때 3.50V로 뜰 뻔한 것을 `regulator` 스펙 확인으로 즉시 차단했습니다.)*
- **실측 효과**: 순차 읽기 **~144 MB/s → 300~306 MB/s (약 2.1배)**, 병렬 랜덤 읽기(QD=16 CQE) **16,480 IOPS**.

##### 패치 0003: PMI632 0mA USB 패스스루 & 1500mA ICL 오버라이드 ([0003-...patch](debian-gta4l/kernel/patches/0003-power-supply-pmi632-chg-wdog-add-passthrough-control.patch))
- **문제**: 24/7 홈서버로 충전기를 계속 꽂아 두면 리튬 배터리가 100% 고전압에 오래 노출되어 부풀어 오릅니다(스웰링). 그런데 `qcom-qg-battery`에는 충전 제한 sysfs가 전혀 없었습니다.
- **하드웨어 원리 (PMI632 SMB5 레지스터)**:
  - `CHGR_CHARGING_ENABLE_CMD` (`0x1042`)의 bit 0을 `0`으로 내리면 **배터리 충전만 끊고 USB 입력 전류가 벅 컨버터를 통해 시스템 전원(`VPH_PWR`)을 직접 공급(진짜 0 mA 패스스루)**합니다.
  - 이때 `MISC_WDOG_PET` 워치독은 20초마다 계속 쓰다듬어 줘야 PMIC가 리셋되지 않습니다.
- **실전에서 터진 치명적 함정 (100 mA ICL 붕괴 버그)**:
  - 패치 v1에서는 `0x1042=0`으로 충전 차단은 됐지만, 부팅 13초 뒤 USB 가젯/Type-C 초기화가 지나면서 **`ICL_STATUS (0x1107)`가 `0x02` (100 mA)로 떨어져 버렸습니다!** USB에서 100 mA밖에 못 받으니 패스스루 모드에서도 배터리가 `-537 mA`(유휴) ~ `-910 mA`(4코어 부하)로 쭉쭉 방전되는 치명적 버그였습니다.
- **최종 해결 로직**:
  1. `/sys/module/pmi632_chg_wdog/parameters/charging_enabled` (`0644`, `0/1`) 노출 + `wd_lock` 뮤텍스 직렬화.
  2. 벽면 충전기(APSD 결과 DCP/FLOAT/OCP/QC2/QC3) 감지 시: `USBIN_CURRENT_LIMIT_CFG (0x1370) = 0x1e (1500 mA)`, `AICL (0x1380)` 활성화, **`USBIN_LOAD_CFG (0x1365) BIT(4)` + `CMD_ICL_OVERRIDE (0x1342) BIT(0)`** 강제 설정 (단, PC USB 포트인 SDP/CDP나 OTG 시에는 안전을 위해 오버라이드 해제).
  3. 5초 주기 워커에서 `ICL_STATUS (0x1107) * 50 mA < 500 mA`면 즉시 1500 mA 재적용, 케이블 재연결로 `0x1042`가 켜지면 즉시 다시 차단.
  - **실측 결과**: 4코어 100% 부하 25초 동안 배터리 전류 **`0.000 mA`**, `VPH_PWR` `4.335 V` 고정, `USB_IN_I` 전류만 상승!

#### 3.2 커널 `.config` 병합 원칙 ([debian-gta4l.fragment](debian-gta4l/kernel/debian-gta4l.fragment))

커널 옵션을 정할 때 반드시 기억해야 할 **4가지 설계 규칙**:
1. **부팅 필수 드라이버는 `=y` (내장), 펌웨어 의존 드라이버는 `=m` (모듈)**:
   - `=y`: `MMC_SDHCI_MSM`, `EXT4_FS`, `DEVTMPFS`, `RD_GZIP`, `DRM_MSM`, `DRM_PANEL_SAMSUNG_GTA4L`, `BATTERY_QCOM_QG`, `CHARGER_PMI632_WDOG`, `USB_DWC3_DUAL_ROLE`, `USB_CONFIGFS_{NCM,RNDIS}` → initramfs에 모듈을 하나도 안 넣어도 부팅 가능!
   - `=m`: `HIMAX_HX83102E_SPI`, `ATH10K_SNOC`, `QCOM_Q6V5_PAS`, `QCOM_FASTRPC`, `VIDEO_QCOM_VENUS`, `SND_SOC_FS18XX` → `/`의 `/lib/firmware`가 마운트된 **이후**에 로드되어야 펌웨어 로드 실패를 피할 수 있음!
2. **Docker / Debian 13 필수 옵션**: cgroup v1/v2(`MEMCG`, `BLK_CGROUP`, `CGROUP_BPF`), 네임스페이스, `OVERLAY_FS=y`, `SECCOMP_FILTER`, Linux 7.2의 **`NETFILTER_XTABLES_LEGACY=y`** + `IP_NF_*`/`NF_TABLES`/`NFT_*`, `SECURITY_APPARMOR=y` (+ `CONFIG_LSM`에 `apparmor` 포함).
3. **3 GB RAM & 성능 옵션**: `LRU_GEN=y` + `LRU_GEN_ENABLED=y` (MGLRU), `TRANSPARENT_HUGEPAGE_MADVISE=y`, `ZRAM=m` + `ZRAM_BACKEND_{LZ4,ZSTD}` + `ZRAM_MULTI_COMP=y`, `PREEMPT=y`, **`HZ_300=y`** (60/30fps 정수 약수), `TCP_CONG_BBR=y` (`DEFAULT_BBR=y`), `NET_SCH_FQ=y` (`DEFAULT_FQ=y`), `DEVFREQ_GOV_{PERFORMANCE,POWERSAVE}=y`.
4. **버전명 및 모듈 압축**: `CONFIG_LOCALVERSION="-debian-gta4l-perf2"`, `LOCALVERSION_AUTO=n`, `MODULE_COMPRESS=n`.

#### 3.3 커널 빌드 명령어
```bash
OUT=/root/sm-t500-build/linux-out
mkdir -p "$OUT"
# 베이스 .config 복사 후 fragment 병합
cp /mnt/c/.../pmaports-gta4l/linux-postmarketos-qcom-sm6115/config-postmarketos-qcom-sm6115.aarch64 "$OUT/.config"
ARCH=arm64 CROSS_COMPILE=aarch64-linux-gnu- KCONFIG_CONFIG="$OUT/.config" \
  ./scripts/kconfig/merge_config.sh -m -O "$OUT" "$OUT/.config" \
  /mnt/c/.../debian-gta4l/kernel/debian-gta4l.fragment
make O="$OUT" ARCH=arm64 CROSS_COMPILE=aarch64-linux-gnu- olddefconfig

# 커널 이미지 + DTB + 모듈 빌드
make O="$OUT" ARCH=arm64 CROSS_COMPILE=aarch64-linux-gnu- -j"$(nproc)" \
  Image.gz qcom/sm6115-samsung-gta4l.dtb modules

# 모듈 스테이징 (디버그 심볼 스트립 → 용량 대폭 절감)
STAGE=/root/sm-t500-build/modules-stage
mkdir -p "$STAGE"
make O="$OUT" ARCH=arm64 CROSS_COMPILE=aarch64-linux-gnu- \
  INSTALL_MOD_PATH="$STAGE" INSTALL_MOD_STRIP=1 modules_install
```
- **검증**: `Image.gz` (~12.8 MiB), `sm6115-samsung-gta4l.dtb` (~72 KiB), 스트립된 `.ko` 모듈 **283개** (초기 `7.2.0-debian-gta4l`은 279개였으나 `perf2`에서 BBR/FQ/devfreq 등이 추가되어 283개가 됨).

---

### Step 4. Debian 13 RootFS, 시스템 오버레이, Initramfs & 이미지 패키징

[build-rootfs-and-images.sh](debian-gta4l/scripts/build-rootfs-and-images.sh)와 [build-bootimg.py](debian-gta4l/scripts/build-bootimg.py)가 수행하는 파이프라인입니다.

#### 4.1 `mmdebstrap`으로 Debian 13 (Trixie `arm64`) RootFS 생성
핵심 포함 패키지:
- **부팅/시스템**: `systemd-sysv`, `udev`, `dbus`, `initramfs-tools`, `e2fsprogs`, `sudo`, `openssh-server`, `ca-certificates`, `systemd-timesyncd`, `zram-tools`, `earlyoom`, `locales`, `tzdata`, `console-setup`
- **퀄컴 & 무선**: `rmtfs`, `tqftpserv`, `qrtr-tools`, `firmware-qcom-soc`, `firmware-atheros`, `network-manager`, `dnsmasq-base`, `bluez`, `rfkill`, `iw`, `wpasupplicant`
  - *Trixie 패키지 주의점*: `pd-mapper` 패키지가 없으므로 커널 내장 `CONFIG_QCOM_PD_MAPPER=m`을 쓰고, `bootmac` 패키지가 없으므로 자체 스크립트 `gta4l-bootmac`을 씁니다.
- **오디오 & GPU 기본**: `pipewire`, `pipewire-pulse`, `pipewire-alsa`, `wireplumber`, `alsa-utils`, `alsa-ucm-conf`, `libegl-mesa0`, `libgles2`, `libgl1-mesa-dri`, `mesa-vulkan-drivers` (Turnip Adreno 610 포함)

#### 4.2 반드시 들어가야 하는 핵심 오버레이 파일들 (`debian-gta4l/overlay/`)

Debian 순정 rootfs만으로는 SM-T500 하드웨어가 제대로 살지 않습니다. 아래 파일들이 **"스마트폰/태블릿을 일반 리눅스 PC처럼 동작하게 만드는 접착제"**입니다.

| 파일 경로 | 역할 및 꼭 알아야 할 원리 |
|---|---|
| `/etc/fstab` | `PARTLABEL=userdata / ext4 defaults,noatime,lazytime,commit=5,errors=remount-ro 0 1` *(UUID 대신 `PARTLABEL=userdata`를 써야 재포맷해도 부팅 유지! `commit=5`로 정전 유실 방지)* |
| `/etc/modules-load.d/gta4l-touch.conf` | `himax-hx83102e-spi`, `focaltech-ft8201-spi` 명시 로드 *(DTS `touchscreen@0`의 첫 `compatible`이 Novatek이라 udev가 Himax를 자동 로드하지 못함!)* |
| `/usr/local/sbin/gta4l-usb-gadget` + `/etc/default/gta4l-usb-gadget` | ConfigFS 비상 USB 네트워크(`172.16.42.1/24`, DHCP `172.16.42.2`). **반드시 `GTA4L_USB_PROTOCOL=ncm` 기본값 사용** *(Windows 11 24H2에서 RNDIS는 Code 10 오류 발생, NCM은 내장 `usbncm.sys`로 즉시 인식!)* |
| `/usr/local/sbin/gta4l-resize-rootfs` | 첫 부팅 시 `findmnt -n -o SOURCE /`로 루트 파티션(`/dev/mmcblk0p80`)을 찾아 온라인 `resize2fs`로 2 GiB → 21.9 GiB 자동 확장 |
| `/usr/local/libexec/gta4l-bootmac` | `androidboot.serialno`의 SHA-256으로 고정 Wi-Fi MAC(`02:4a:...`)과 BT MAC(`02:46:...`) 부여. **BlueZ 5.82 치명 버그 회피**: `btmgmt`에 `</dev/null`을 주면 무한 대기하므로 **반드시 `: \| btmgmt ...` (pollable pipe stdin)** + `timeout 12` + `*[Cc]omplete*` 매칭 + `rfkill unblock 0` 사용! |
| `/usr/share/alsa/ucm2/.../Samsung-Galaxy-Tab-A7.conf` + `/etc/wireplumber/wireplumber.conf.d/50-gta4l-s16.conf` | 4앰프 스피커(`PRI_MI2S_RX`)·헤드폰·마이크 라우팅 + **`audio.format = "S16LE"` 강제** *(기본 S24LE에서는 DSP 볼륨이 극도로 작게 들림)* |
| `/etc/NetworkManager/conf.d/90-gta4l-scan.conf` | `wifi.scan-rand-mac-address=no` *(WCN3990은 랜덤 MAC 스캔 시 AP를 놓침)* |
| `/etc/systemd/timesyncd.conf.d/90-gta4l-ntp.conf` | PMIC RTC가 재부팅 시 초기화되므로 NTP 서버 필수 지정 *(미설치 시 APT 서명 실패 + Firefox HTTPS 인증서 오류 발생)* |
| `/etc/udev/rules.d/90-gta4l-jack.rules` | SoundWire TX 버스(`a740000.soundwire`) `power/control=on` 유지 (이어폰 잭 감지용) |
| `/usr/local/libexec/gta4l-battery-count` | 재부팅 전후 QGauge `charge_full`/`charge_now` 저장·복원 |

> **Windows 호스트에서 빌드할 때 자주 당하는 함정**: Git이 `core.fileMode=false`로 체크아웃되면 `/usr/local/bin/*` 스크립트 권한이 `0644`가 되고 CRLF 줄바꿈이 섞일 수 있습니다. rootfs로 오버레이를 복사할 때 **반드시 `useradd debian` 이전에 복사**(`/etc/skel`이 `/home/debian`에 자동 반영되도록)하고, LF 정규화 + `chmod 0755`를 명시하세요!

#### 4.3 Initramfs 생성 & Android v2 `boot.img` + `dtbo.img` + `userdata.img` 조립

1. **Initramfs 생성** (chroot 내부):
   - `/etc/initramfs-tools/initramfs.conf`에 `MODULES=list`, `COMPRESS=gzip`, `FSTYPE=ext4` 설정, `/etc/initramfs-tools/modules`는 비워둠 (핵심 드라이버가 커널 내장이므로 ~11 MiB로 가볍게 생성).
   - `chroot "$ROOTFS" update-initramfs -c -k 7.2.0-debian-gta4l-perf2`
2. **Android v2 `boot.img` (Inline FIT 포함) 생성**:
   ```bash
   python3 debian-gta4l/scripts/build-bootimg.py \
     --kernel debian-gta4l/out/kernel/Image.gz \
     --initramfs debian-gta4l/out/images/initrd.img-7.2.0-debian-gta4l \
     --dtb debian-gta4l/out/kernel/sm6115-samsung-gta4l.dtb \
     --uboot debian-gta4l/out/uboot/u-boot-nodtb.bin.gz \
     --uboot-dtb debian-gta4l/out/uboot/sm6115-samsung-gta4l.dtb \
     --cmdline "root=PARTLABEL=userdata rw rootwait console=ttyMSM0,115200 console=tty0 quiet loglevel=3 rcupdate.rcu_expedited=1 clk_ignore_unused pd_ignore_unused" \
     --out debian-gta4l/out/images/boot.img \
     --odin-tar debian-gta4l/out/images/gta4l-debian-boot.tar
   ```
   *(참고: 초기 디버깅 시 부팅 로그를 화면에서 보고 싶다면 `quiet loglevel=3` 대신 `loglevel=8`을 쓰세요.)*
3. **24 MiB 빈 `dtbo.img` 및 Odin용 `gta4l-debian-boot-dtbo.tar` 생성**:
   ```bash
   truncate -s 25165824 dtbo.img   # 정확히 24 MiB (0x00)
   tar --format=ustar -cf gta4l-debian-boot-dtbo.tar boot.img dtbo.img
   ```
4. **`userdata.img` (Android Sparse ext4) 생성**:
   ```bash
   # 충분한 여유공간(>=600 MiB)으로 raw ext4 이미지 생성 (-m 0: 예약블록 0%)
   mke2fs -t ext4 -m 0 -b 4096 -L debian-gta4l -d "$ROOTFS" userdata.raw.img 2200M
   e2fsck -fn userdata.raw.img
   # Android sparse 포맷으로 변환 (fastboot 플래싱용)
   img2simg userdata.raw.img userdata.img 4096
   ```
   > **주의**: `build-rootfs-and-images.sh` 183번 줄에 과거 커널 기준 `279`개 모듈 수 하드코딩 검사가 남아 있습니다. `perf2`(283개) 커널로 전체 이미지를 다시 구울 때는 숫자 비교 대신 필수 모듈 존재 여부 검사로 바꾸세요.

---

### Step 5. 기기 플래싱 & 첫 네이티브 부팅

#### 5.1 최초 설치: Odin3 (`boot` + `dtbo`) + U-Boot Fastboot (`userdata`)
**절대 Odin3에 `userdata.img`까지 묶어서 한 번에 플래싱하지 마세요!**
Ubuntu의 `img2simg`가 이미지 끝에 생성하는 대용량 `FILL(0xCAC2)` 청크를 삼성 Download Mode의 sparse 파서가 처리하지 못해 **98%에서 `Set Warranty Bit : Sparse`로 영구 멈춤**이 발생합니다. 대신 아래 2단계가 100% 확실합니다.

1. **1단계 — 진짜 Download Mode 진입 & `boot`+`dtbo` 플래싱**:
   - 전원 완전히 끄기 → **`Vol Up + Vol Down` 동시 누른 채 USB 연결** → 경고 화면에서 `Vol Up` 짧게 눌러 진입.
   - 화면에 **`OEM LOCK : OFF (U)`**가 떠 있는지 확인! *(주의: 부팅 실패로 ABL이 떨어뜨린 가짜/에러 Download 화면은 `OEM LOCK : ON (U)`가 뜨며 Odin이 `FAIL! (Auth)`를 뱉습니다.)*
   - PC에서 **Odin3 v3.14.1** 실행 → `AP` 슬롯에 `gta4l-debian-boot-dtbo.tar` 선택 → `Start` (약 3초 완료).
2. **2단계 — U-Boot Fastboot로 `userdata.img` 플래싱**:
   - 재부팅 시 U-Boot 화면이 뜨면 `Vol Down`으로 카운트다운 정지 → **`2. Enter fastboot mode`** 선택.
   - Windows PC에서 장치가 `Android`(`VID_18D1&PID_4EE0`)로 뜨면 Google USB Driver(`android_winusb.inf`) 설치.
   - PowerShell에서 실행 (약 100초 소요):
     ```powershell
     fastboot flash userdata debian-gta4l/out/images/userdata.img
     fastboot reboot
     ```
3. **3단계 — 첫 부팅 & 접속 확인**:
   - 펭귄 8마리(8코어) + `Debian GNU/Linux 13 sm-t500 tty1` 프롬프트 출현!
   - USB NCM(`172.16.42.1`) 또는 USB 키보드로 Wi-Fi 연결(`nmcli dev wifi connect "<SSID>" password "<PW>"`) 후 PC에서 `ssh debian@<IP>` 접속.
   - 필수 1차 검증 명령어:
     ```bash
     ps -p 1 -o comm=                 # systemd 여야 함
     uname -r                         # 7.2.0-debian-gta4l-perf2
     systemctl --failed               # 0 loaded units
     df -h /                          # ~22G (자동 확장 확인; 안 됐으면 sudo resize2fs /dev/mmcblk0p80)
     dmesg | grep -iE 'himax|ath10k|venus|pmi632|mmc0'
     ```

#### 5.2 정착 이후: Odin 없이 SSH로 3초 만에 커널만 업데이트하기
Debian이 부팅된 이후에는 커널·DTB·initramfs를 바꿀 때마다 Download Mode나 Fastboot에 들어갈 필요가 없습니다! 태블릿 SSH 루트에서 직접 `boot` 파티션(`/dev/mmcblk0p69`, 96 MiB)에 쓰고 **SHA-256 재읽기 검증** 후 재부팅하면 끝납니다.

```bash
# 1. [필수] 플래싱 직전 현재 정상 부팅되는 boot 파티션 전체(96 MiB) 백업
sudo dd if=/dev/mmcblk0p69 of=/var/tmp/boot-backup.img bs=4096 status=progress
sha256sum /var/tmp/boot-backup.img

# 2. 새 boot.img 크기와 해시 확인 (반드시 <= 100,663,296 bytes)
IMG=/tmp/boot-new.img
SIZE=$(stat -c %s "$IMG")
EXP=$(sha256sum "$IMG" | awk '{print $1}')

# 3. 기록 + 강제 동기화 + 정확히 같은 바이트 수만큼 다시 읽어 SHA-256 일치 검증!
sudo dd if="$IMG" of=/dev/mmcblk0p69 bs=4096 conv=fsync status=progress
GOT=$(sudo head -c "$SIZE" /dev/mmcblk0p69 | sha256sum | awk '{print $1}')
test "$EXP" = "$GOT" && echo "VERIFY OK — SAFE TO REBOOT" || echo "MISMATCH! RESTORE BACKUP!"
```
> **중요**: 태블릿에서 `apt upgrade`가 `/boot/initrd.img`를 갱신해도 실제 `boot` 파티션(`mmcblk0p69`)은 바뀌지 않습니다. 커널/모듈을 교체할 때는 반드시 `modules.tar.gz`를 `/usr/lib/modules/`에 풀고 `depmod -a <ver>` 후 위 절차로 `boot.img`를 갱신해야 합니다.

---

### Step 6. Wayland 데스크톱 (Labwc), 터치 보정, 한글 입력 & 멀티터치 제스처

3 GB RAM 태블릿에서 무거운 GNOME/KDE 대신 **Labwc (경량 wlroots 기반 Openbox 스타일 Wayland 컴포지터) + Waybar + Foot + Greetd** 조합을 선택하면 GUI 전체를 띄우고도 가용 RAM이 2.1 GiB 이상 남습니다.

#### 6.1 패키지 설치 시 `/boot` 보호 습관
태블릿에서 `apt-get install`을 실행하면 `initramfs-tools` 트리거가 `/boot/initrd.img`를 건드릴 수 있습니다. 대량 설치 시 `INITRD=No` 또는 `/boot` 읽기 전용 바인드 마운트로 보호합니다.
```bash
sudo apt-get update
sudo INITRD=No apt-get install -y \
  labwc waybar foot fuzzel swaybg swayidle wlr-randr wlopm brightnessctl wl-clipboard wtype \
  greetd tuigreet fonts-noto-cjk fonts-noto-color-emoji \
  firefox-esr firefox-esr-l10n-ko fcitx5 fcitx5-hangul fcitx5-frontend-gtk3 fcitx5-frontend-gtk4 fcitx5-frontend-qt5 fcitx5-frontend-qt6 \
  pcmanfm mousepad imv pavucontrol nm-connection-editor blueman htop btop python3-evdev
```

#### 6.2 `greetd` VT7 자동로그인 (2가지 함정 피하기)
- **함정 1**: `vt = 1`에 두면 커널/systemd `[ OK ]` 부팅 로그가 로그인 화면을 덮어씁니다 → **반드시 `vt = 7`** 사용.
- **함정 2**: `[default_session]`에 바로 `labwc`를 넣으면 세션 클래스가 `CLASS=greeter`가 되어 권한이 꼬입니다 → **`[initial_session]`에 `user = "debian"` + `labwc`**, `[default_session]`에는 `tuigreet` 폴백을 넣습니다 (`/etc/greetd/config.toml`).
```toml
[terminal]
vt = 7

[initial_session]
command = "/usr/bin/labwc"
user = "debian"

[default_session]
command = "tuigreet --cmd /usr/bin/labwc"
user = "_greetd"
```

#### 6.3 디스플레이 회전 & 밝기 하한 보호
- `labwc/autostart`: `wlr-randr --output DSI-1 --transform 90 --scale 1.5`
  - `Transform: 90`이 **전원·볼륨 버튼과 전면 카메라가 위쪽으로 오는 정방향 가로(2000×1200 논리 1333×800)**입니다. (`Transform: 270`은 화면이 180° 거꾸로 뒤집힘!)
- `brightnessctl`은 반드시 **`--min-value=45`** 지정 (최대 `4095`; 45 미만에서는 백라이트가 완전히 꺼져 블랙아웃처럼 보임).

#### 6.4 터치스크린 2대 치명 함정 완전 정복 (가장 중요!)

세션 1에서 가장 많은 시간을 쓴 영역입니다. 원리를 정확히 알면 1분 만에 끝납니다.

1. **함정 A — `mapToOutput` 이중 회전과 정확한 보정 행렬 (`-1 0 1 0 -1 1`)**:
   - Himax 패널은 물리적으로 세로 기준 **180° 반전**(`qcom,mdss-dsi-panel-orientation = "180"`) 장착되어 있습니다.
   - `labwc`의 `<touch mapToOutput="DSI-1"/>`는 디스플레이의 `Transform: 90` 회전을 **이미 자동으로 터치에 적용**합니다!
   - 따라서 libinput/rc.xml에 90° 회전 행렬(`0 1 0 -1 0 1`)까지 또 넣으면 **90° 시계방향으로 두 번 회전**되어 엉뚱한 곳이 눌립니다.
   - **정답**: 물리 180° 반전만 상쇄하는 **`-1 0 1 0 -1 1`**을 `/etc/udev/rules.d/90-gta4l-touch.rules`와 `~/.config/labwc/rc.xml` 양쪽에 동일하게 적용!
2. **함정 B — USB 마우스를 뽑으면 터치가 완전히 죽는 `mouseEmulation="yes"` 버그**:
   - `labwc 0.8.3`에서 `mouseEmulation="yes"`를 켜면 터치 입력을 `wl_pointer`(마우스 이벤트)로 변환해 앱에 보냅니다.
   - 그런데 **물리 USB 마우스를 뽑으면 `labwc`가 `wl_seat.capabilities`에서 `pointer`를 빼고 `keyboard + touch (6)`만 광고**합니다. 앱들은 `wl_pointer`를 바인딩하지 않으므로 변환된 클릭 이벤트를 **전부 무시**합니다 (`evtest`와 `libinput`에는 터치가 살아있는데 화면은 완전 먹통!).
   - **정답**: `rc.xml`에서 반드시 **`mouseEmulation="no"`**로 설정해 네이티브 `wl_touch`를 전달하고, 우클릭이 필요할 때는 아래 `uinput` 가상 포인터 데몬을 씁니다!
   ```xml
   <touch deviceName="Himax HX83102E Touchscreen" mapToOutput="DSI-1" mouseEmulation="no" />
   ```

#### 6.5 한글 2벌식 화상키보드(`wvkbd-gta4l`), 멀티터치 제스처 & 작업표시줄
- **2벌식 한글 OSK ([build-wvkbd-hangul.sh](debian-gta4l/scripts/build-wvkbd-hangul.sh))**:
  - Debian 기본 `wvkbd-mobintl`에는 한글 레이아웃이 없고, 업스트림 최신 git 소스는 `wl_compositor` v6를 강제 바인딩해서 `labwc 0.8.3`(v5)에서 크래시합니다.
  - 해결: 소스에서 `wl_compositor` 버전을 `version < 6 ? version : 6`으로 클램프하고, `LandscapeHangul` 2벌식 레이아웃 + 레이아웃 전환 시 `gta4l-ime set-ko|set-en`(`fcitx5-remote` 연동) 훅을 넣어 `/usr/local/bin/wvkbd-gta4l`로 컴파일합니다.
- **멀티터치 제스처 + 우클릭 ([gta4l-touch-gestures](debian-gta4l/overlay-labwc/usr/local/bin/gta4l-touch-gestures))**:
  - `/etc/udev/rules.d/90-gta4l-uinput.rules`로 `input` 그룹에 `/dev/uinput` 권한 부여 → 파이썬 `evdev` 데몬이 가상 포인터(`SM-T500 Virtual Pointer`)를 생성.
  - 1손가락 0.6초 길게 누르기 / 2손가락 탭 → **우클릭**, 3손가락 탭 → **키보드 토글**, 3손가락 위 스와이프 → **앱 런처(`fuzzel`)**, 좌/우 스와이프 → **`Alt+Tab` (`wtype`)**, 하단 엣지 스와이프 업 → **키보드 열기**.
- **멀티태스킹 & 한글 UI**:
  - Waybar 중앙에 `wlr/taskbar` 모듈 배치, 상단에 `한/EN`(`gta4l-ime`, `SIGRTMIN+8`), `BT`, `Br-/Br+`, `⏾`(화면 끄기), 충전 와트 배지 배치.
  - `ko_KR.UTF-8` 로케일 생성 + `labwc/environment`에 `LANG=ko_KR.UTF-8`, `XMODIFIERS=@im=fcitx`, `QT_IM_MODULE=fcitx`, `GTK_IM_MODULE=wayland` 설정.

---

### Step 7. GPU·영상 하드웨어 가속, 오디오, 블루투스 & ADSP 센서

#### 7.1 Adreno 610 GPU (OpenGL 4.6 / GLES 3.2 / Vulkan Turnip)
- `labwc/environment`에 두 변수를 추가합니다:
  ```sh
  MESA_SHADER_CACHE_MAX_SIZE=512M
  VK_DRIVER_FILES=/usr/share/vulkan/icd.d/freedreno_icd.json
  ```
  *(주의: `VK_DRIVER_FILES`를 지정하지 않으면 CPU 소프트웨어 Vulkan인 `llvmpipe`가 함께 노출되어 일부 앱이 GPU 대신 CPU를 잡습니다.)*
- 검증: `glxinfo -B` / `eglinfo` → `FD610`, `vulkaninfo --summary` → `Turnip Adreno (TM) 610` 단독 노출 확인.

#### 7.2 Qualcomm Venus 하드웨어 영상 디코딩 & Firefox YouTube 튜닝
- **하드웨어 한계 이해**: SM-T500 순정 Venus 펌웨어 `6.0.49`는 `/dev/video0` (Stateful V4L2-M2M)로 **H.264 / HEVC 디코딩만 지원**하며, VP9/AV1 디코딩과 인코딩은 지원하지 않습니다.
- **실측 효과**: 1080p60 H.264 기준 소프트웨어 디코딩은 **506% CPU**를 먹지만, Venus `h264_v4l2m2m`은 **8.8% CPU (57배 절감)**로 디코딩합니다!
- **60fps 병목의 진짜 원인**: Venus는 1080p60을 100fps로 디코딩하지만, **`labwc` `gles2`가 1200×2000 전체화면을 `Transform: 90` 회전 + `Scale: 1.5` 스케일링 합성하는 비용 때문에 실효 표시 프레임이 ~41fps에서 막힙니다.** 따라서 `mpv.conf`와 [gta4l-play](debian-gta4l/overlay-labwc/usr/local/bin/gta4l-play)는 `hwdec=v4l2m2m-copy` + `avc1 720p~1080p ≤30fps` 포맷을 우선 선택합니다.
- **YouTube 재생 (`yt-dlp` + `Deno`)**: Debian 기본 `yt-dlp`는 오래되어 YouTube에서 실패하므로 최신 업스트림 `yt-dlp` zipapp을 `/usr/local/bin/yt-dlp`에 두고, EJS 챌린지용 `Deno` arm64를 `/usr/local/bin/deno`에 설치합니다.
- **Firefox ESR (`/etc/firefox-esr/90-gta4l.js`)**: Linux Firefox는 V4L2-M2M 디코더를 직접 쓰지 못하므로, 최소한 무거운 AV1/VP9 MSE를 꺼서 H.264만 받도록 강제합니다 (`media.av1.enabled=false`, `media.mediasource.vp9.enabled=false`, `gfx.webrender.all=true`, `dom.ipc.processCount=2`, `browser.tabs.unloadOnLowMemory=true`, `browser.sessionstore.interval=60000`).

#### 7.3 ADSP FastRPC & 조도 센서 (선택 Phase 5B)
- **주의**: ADSP 센서 데몬(`hexagonrpcd`)은 **내 기기의 `soc_id=444` 레지스트리 313개 파일**과 일치해야 하며, 절전 진입 시 ADSP를 크래시시키지 않도록 `gta4l-sensors-sleep.service`로 `sleep.target` 전후에 중지/재시작해야 합니다.
- 빌드 흐름 ([build-hexagonrpcd.sh](debian-gta4l/scripts/build-hexagonrpcd.sh), [install-phase5b-apps-and-als.sh](debian-gta4l/scripts/install-phase5b-apps-and-als.sh)):
  1. `linux-msm/hexagonrpc`에 `sns_reg_version` 패치 적용 + `libhexagonrpc` 정적 링크로 크로스 컴파일 → `/usr/local/bin/hexagonrpcd-gta4l`
  2. `fastrpc` 시스템 유저 + `/dev/fastrpc-adsp` 권한 규칙 + `hexagonrpcd-adsp-rootpd` / `sensorspd` 기동 후 `remoteproc` 상태가 `running`이고 오디오 카드가 살아있는지 반드시 확인!
  3. Trixie에 `libssc`가 없고 기본 `iio-sensor-proxy 3.7`은 SSC를 못 쓰므로, 태블릿에서 직접 `libssc 0.4.4` + `iio-sensor-proxy 3.9` (`-Dssc-support=enabled`, systemd drop-in에 `RestrictAddressFamilies=AF_QIPCRTR` 추가, udev는 `ssc-light`만 허용)를 소스 빌드합니다.

---

### Step 8. 시스템 성능 최적화 & 32GB 저장공간 확장 (Codex 검수 반영판)

Session 1(1차 최적화) → Session 2(2차 극한 최적화) → **Session 3(Codex 객관적 감사)**를 모두 거친 뒤, **"진짜 효과가 입증되어 반드시 적용해야 할 것"**과 **"부작용·과장이 있어 주의/제외해야 할 것"**을 명확히 구분해 정리합니다.

#### 8.1 효과가 확실히 검증된 핵심 최적화 (필수 적용)

| 영역 | 설정 내용 | 실측 효과 (Codex 재검증 포함) |
|---|---|---|
| **eMMC 5.1 고속화** | 패치 `0002` (HS400ES + CQE + 2.96V 고정) + udev `scheduler=none`, `read_ahead_kb=512`, `rq_affinity=2` | 순차 `O_DIRECT` 읽기 **144 → 300~306 MB/s (~2.1배)**, 4K 랜덤 QD1 **3,412 → 4,363 IOPS (+28%)**, 병렬 QD16 **16,480 IOPS** |
| **ARM64 mTHP + MGLRU** | `gta4l-mglru.service`: MGLRU `enabled=7`, `min_ttl_ms=1000` + ARM64 mTHP `16kB~256kB = always` (`shmem: within_size`), `512kB~2048kB = madvise`, `defrag=defer+madvise` | Cortex-A73 4KiB 페이지 폴트 오버헤드 대폭 감소: 64 MiB 첫 접근 **540.0 ms → 27.6 ms (19.6배)**, 256 MiB mmap **27.1배** *(이미 할당된 메모리 `memcpy`는 +7.8%)* |
| **ZRAM 3 GiB `lz4`** | `/etc/default/zramswap`: `ALGO=lz4`, `SIZE=3072`, `PRIORITY=100` + `vm.swappiness=160`, `vm.page-cluster=0` | `zstd` 대비 쓰기 **3.3배(68 → 226 MB/s)**, 읽기 **2.7배(267 → 723 MB/s)** (압축비는 1.83× → 1.59×) |
| **부팅 시간 단축** | `gta4l-bootmac` BlueZ 5.82 stdin 버그 수정 + 커널 cmdline에서 `earlycon`·`loglevel=8` 제거 (`quiet loglevel=3 rcupdate.rcu_expedited=1`) | 부팅 시간 **152.38초 → 31.68초 → 22.84~23.72초 (약 6.5배 단축)** |
| **IRQ 분산 & Wi-Fi RPS** | `gta4l-perf`가 GICv3 IRQ 16개(`WLAN_CE_0..11`, `gpu-irq`, `venus`, `mmc0`, `4a80000.spi`)를 CPU 0과 BIG 코어(4~7)에서 떼어내 LITTLE **CPU 1~3**으로 분산 + `wl*` `rps_cpus=0e` | UI/연산 코어(BIG 4~7) 인터럽트 간섭 제거 |
| **로컬 DNS 캐시 & OOM 보호** | NetworkManager `dns=dnsmasq` (`cache-size=2000`, `min-cache-ttl=300`) + `earlyoom` (`-m 4 -s 5`, Firefox 우선 종료, 핵심 데몬 보호) | 반복 DNS 조회 **5.43 → 2.08 ms** (콜드 대비 18배), 3GB RAM 프리징 방지 |
| **프로세스 우선순위 & 격리** | `labwc` / `gta4l-touch-gestures` `nice -10`, `user-1000.slice` (`CPUWeight=200`, `MemoryLow=512M`), `apt-daily`/`e2scrub` 등 백그라운드 작업은 `AllowedCPUs=0-3`, `Nice=19`, `IOSchedulingClass=idle` | 백그라운드 업데이트 중 UI 버벅임 방지 |
| **32GB 저장공간 확장 (+5.2 GiB)** | GPT를 건드리지 않고 미사용 Android `super` 파티션(`/dev/mmcblk0p73`, 5.3 GiB)만 `mkfs.ext4 -m 0 -L gta4l-data` 포맷 → `/mnt/data` 영구 마운트 (`nofail`) + `~/Downloads` 바인드 마운트 | 가용 공간 **22G → 27G (+5.2 GiB)** 확보하면서 **Odin 순정 복구 100% 유지** *(단, Docker 등 루트 데몬 데이터를 `/mnt/data`에 둘 경우 상위 디렉터리는 `root:root` 소유로 격리하고 사용자 폴더만 `debian` 소유로 줄 것!)* |

#### 8.2 실전 교훈: 피해야 할 함정 & Codex 검수에서 잡힌 5가지 주의점

1. **`ext4` `commit=60`은 쓰지 말고 기본 `commit=5` 유지**: Session 2에서 eMMC 쓰기를 줄이려 `commit=60`을 넣었지만, 정전/강제 재부팅 시 최근 60초 분량의 메타데이터·파일 변경이 통째로 날아갈 수 있으며 읽기 벤치로 정당화되지 않습니다. Session 3에서 **`commit=5`로 복원**했습니다.
2. **`schedutil rate_limit_us=500` 역효과**: 1차 최적화 때 500 µs로 줄였더니 오히려 단코어 버스트 성능이 **-18%~-23% 하락**했습니다. `balanced`는 `rate_limit_us=2000`을 쓰고, 24/7 상시 전원/반응성 위주라면 `performance` + **4단계 발열 히스테리시스(74/79/83°C 감속 ↔ 67/71/75°C 자동 복귀)**를 씁니다.
   - *코드 주의*: 현재 `gta4l-perf` 발열 가드의 초기 15회 루프에 감속 단계를 확인하지 않고 `uclamp.min=50%`를 덮어쓰는 작은 결함이 있습니다(부팅 20초~50초 사이에 74°C를 넘을 때만 발현; 최대 클럭 제한은 정상 유지). 직접 수정할 때는 감속 티어(`tier > 0`)일 때 `uclamp.min` 재설정을 건너뛰도록 가드하세요.
3. **`sysctl.d` 파일명 충돌 주의**: `90-gta4l-vm.conf`가 알파벳 순서상 `90-gta4l-perf.conf`보다 뒤에 읽혀 VM 튜닝을 조용히 덮어쓴 적이 있습니다. `sysctl.d` 설정은 반드시 단일 파일(`90-gta4l-perf.conf`)로 통합하세요.
4. **근거 없는 기능 비활성화 주의**: `kpti=off` (이 CPU는 Meltdown `Not affected`지만 단독 이득 미검증), eMMC `iostats=0` (성능 추적 수단 상실), Firefox `accessibility.force_disabled=1` (접근성 기능 상실) 등은 체감 이득 근거가 약하므로 원하면 기본값으로 두어도 무방합니다.
5. **벤치마크 숫자 비판적 검증 습관**:
   - `4.83배 랜덤 IOPS`는 실제로는 `QD=1` vs `QD=16` 비교였습니다 (동일 `QD=1` 기준은 `+28%`).
   - `18배 DNS`는 콜드 쿼리 vs 캐시 히트 비교였습니다 (동일 캐시/반복 비교는 `5.43 → 2.08 ms`).
   - **항상 "동일 조건(same queue depth, same workload) 전/후 비교"**로 검증해야 진짜 최적화를 가려낼 수 있습니다.

---

### Step 9. 24/7 홈서버 DPMS 화면 끄기 & PMI632 0mA 배터리 패스스루

#### 9.1 홈서버용 화면 끄기 (절대 `s2idle` Suspend가 아님!)
- 일반 리눅스의 `Suspend (s2idle)`는 CPU·네트워크·Docker·SSH를 전부 동결시킵니다.
- **24/7 홈서버 해법**:
  1. `/etc/systemd/logind.conf.d/90-gta4l-homeserver.conf`: `HandlePowerKey=ignore`, `HandlePowerKeyLongPress=poweroff`, `IdleAction=ignore`
  2. `labwc/rc.xml`: `XF86PowerOff` → `/usr/local/bin/gta4l-screen toggle` (`wlopm --off DSI-1` / `--on DSI-1`, 백라이트+디스플레이만 끄고 CPU/SSH/Docker는 100% 가동)
  3. `swayidle -w timeout 300 'gta4l-screen off'`: 5분 무조작 시 자동 화면 소등 (디바운스 1000ms로 `swayidle` 즉시 재점등 레이스 방지)
  4. `/etc/NetworkManager/conf.d/90-gta4l-wifi-powersave.conf`: `wifi.powersave = 2` (Wi-Fi 절전 꺼서 SSH 지연/끊김 방지)

#### 9.2 PMI632 0mA USB 패스스루 & 50–60% 배터리 가드
패치 `0003`이 포함된 커널(`7.2.0-debian-gta4l-perf2`) 위에서 [gta4l-charge](debian-gta4l/overlay/usr/local/bin/gta4l-charge)와 `gta4l-charge-guard.timer`(30초 주기)가 동작합니다.

- **동작 규칙 (`/etc/default/gta4l-charge`)**:
  - `GTA4L_CHARGE_MODE=auto`, `START=50`, `STOP=60`, `EMERGENCY=15`
  - **최우선 안전장치**: 잔량 `<= 15%`면 어떤 모드든 강제로 충전 재개(`1`)
  - `auto` 모드: `>= 60%` → 패스스루(`0`), `<= 50%` → 충전(`1`), `51~59%` → 현재 상태 유지(히스테리시스)
  - 수동 명령: `sudo gta4l-charge status | auto | passthrough | full | set 45 55`
- **실기기 하드웨어 텔레메트리 검증법 (반드시 전류까지 확인!)**:
  ```bash
  # 1. sysfs 및 레지스터 확인
  cat /sys/module/pmi632_chg_wdog/parameters/charging_enabled   # N (패스스루) / Y (충전)
  cat /sys/class/power_supply/qcom-qg-battery/capacity
  cat /sys/class/power_supply/qcom-qg-battery/current_now      # 0 (패스스루 시!)
  sudo gta4l-charge status
  # 2. 4코어 부하 테스트 중에도 current_now == 0 이고 USB_IN_I만 올라가는지 확인!
  ```
  > **검증 시 주의사항**: `qcom-qg-battery/current_now`는 커널이 약 **10초 간격**으로 캐시 갱신합니다. `full` ↔ `auto` 전환 직후에는 최소 12~15초 뒤에 읽어야 실제 전류 변화(`0 mA` ↔ `+770 mA`)가 정확히 찍힙니다.

---

### Step 10. 순정 Android 복구 & 하드웨어 한계 체크리스트

#### 10.1 3단계 복구 안전망
1. **커널/부트 패치만 롤백 (SSH 가능 시)**:
   `sudo dd if=/var/tmp/boot-backup.img of=/dev/mmcblk0p69 bs=4096 conv=fsync && sudo reboot`
2. **순정 Android로 빠른 복귀 (`userdata` 보존 안 됨 / `boot`+`dtbo`만 복구)**:
   Download Mode(`Vol Up + Vol Down + USB`) → Odin3 `AP` 슬롯에 `backups/<SERIAL>/restore-stock-boot-dtbo.tar` 플래싱.
3. **완전 공장 출하 Android 12 복구**:
   Download Mode 진입 → Odin3에서 `OriginalOS/`의 `BL`, `AP`, `CSC` (데이터 초기화 포함) 플래싱. *(GPT 80개 파티션을 건드리지 않았으므로 언제든 100% 성공!)*

#### 10.2 알고 넘어가야 할 SM-T500 하드웨어 제약
- **헤드폰 3.5mm 잭**: 좌측 채널만 출력 (WCD937x HPHR PDM 워치독 트립; 내장 4스피커와 블루투스 오디오 LDAC/aptX/AAC/SBC는 정상).
- **USB OTG + 동시 충전 불가**: PMI632에 USB PD PHY가 없어 하드웨어적으로 불가능.
- **충전 최대 전력**: 메인라인 QC/AFC/PD 드라이버 미지원으로 **5V × 1.5A (최대 7.5W)** 고정 (화면+시스템 소비 ~3W 제외하면 실 순충전 ~+3.6~4.8W).
- **미지원 기능**: 카메라, GPS, Venus VP9 디코딩 및 하드웨어 인코딩.

---

## PART 3. 실전 트러블슈팅 백과사전

### 3.1 모바일 리눅스 포팅 계층별 디버깅 방법론

문제가 생겼을 때 감으로 찍지 말고 **항상 아래에서 위로(Bottom-Up) 레이어를 잘라내며 원인 위치를 확정**하세요:

1. **부트로더 / ABL 레이어** (화면 깜빡이고 Download Mode 직행):
   - `dtbo`가 24 MiB `0x00`인가? `boot.img` 크기가 96 MiB 이하인가? `OEM LOCK : OFF (U)`인 진짜 Download Mode인가? U-Boot DTB에 터치 스텁 노드가 살아있는가?
2. **커널 / 드라이버 / PMIC 레이어** (`dmesg`, `/sys/kernel/debug/regmap/`):
   - 펌웨어 로드 실패인가? (`dmesg | grep -i firmware`) → `/lib/firmware` 경로 및 모듈(`=m`) 여부 확인.
   - 전원/충전 문제인가? → `qcom-qg-battery/current_now` + PMIC ADC `in_voltage_usb_in_i_uv_input` + `regmap` 레지스터(`0x1042`, `0x1006`, `0x1107`, `0x1109`) 직접 덤프!
3. **입력 / udev 레이어** (`/proc/interrupts`, `evtest`, `libinput debug-events`, `udevadm info`):
   - 터치 안 됨 → ① `cat /proc/interrupts | grep himax` (하드웨어 IRQ 올라가나?) → ② `sudo evtest /dev/input/event4` (커널이 좌표를 내보내나?) → ③ `sudo libinput debug-events` (보정 행렬이 맞나?).
4. **systemd / 부팅 지연 레이어**:
   - `systemd-analyze time`, `systemd-analyze blame`, `systemd-analyze critical-chain`, `systemctl --failed`, `journalctl -b -u <서비스>`.
5. **Wayland / GUI 레이어**:
   - 앱에 입력이 안 먹으면 **`WAYLAND_DEBUG=1 <앱>`**으로 `wl_seat.capabilities`와 `wl_touch`/`wl_pointer` 프로토콜 이벤트가 실제로 전달되는지 확인! (Session 1에서 `mouseEmulation="yes"` 버그를 한 방에 잡은 결정적 도구).

### 3.2 3개 세션에서 실제로 터진 장애 18선 요약표

| # | 증상 | 근본 원인 | 확정 해결책 |
|---:|---|---|---|
| 1 | `mmdebstrap` Trixie GPG 실패 | Ubuntu 22.04에 Trixie 키 없음 + `_apt`가 `/root` 읽기 불가 | `debian-archive-keyring_2025.1` 추출 + `--aptopt='APT::Sandbox::User "root"'` |
| 2 | WSL 재시작 후 `arm64` chroot 실행 불가 | `binfmt-support`가 `systemd-binfmt`보다 먼저 뜸 | `binfmt-support.service.d`에 `After=systemd-binfmt.service` 추가 |
| 3 | Himax 터치 `bad partition count 0` | `Himax_firmware_lide_hsd.bin` 1 KiB 헤더로 테이블이 `0x10400`에 위치 | 커널 패치 `0001`로 1K 맵코드 헤더 파싱 추가 |
| 4 | 첫 부팅 시 Himax 모듈 미로드 | DTS `touchscreen@0` 첫 `compatible`이 Novatek | `/etc/modules-load.d/gta4l-touch.conf`에 명시 등록 |
| 5 | `boot.img`만 플래시 시 Download Mode 직행 | `dtbo` 20개 오버레이가 메인라인 DTB 병합 실패 | 24 MiB all-`0x00` `dtbo.img` 함께 플래싱 |
| 6 | Odin3 `FAIL! (Auth)` 오류 | ABL 에러 화면(`OEM LOCK: ON`)에서 플래시 시도 | 전원 끄고 `Vol Up+Down+USB` 정식 Download Mode(`OEM LOCK: OFF`) 진입 |
| 7 | Odin3 `userdata.img` 98% 무한 멈춤 | `img2simg`의 812 MiB `FILL` 청크를 삼성 파서가 거부 | U-Boot `fastboot flash userdata userdata.img` 사용 |
| 8 | Windows 11 24H2 USB RNDIS Code 10 | Win11 24H2 복합 RNDIS 드라이버 호환 깨짐 | `/etc/default/gta4l-usb-gadget` 기본값을 `ncm`으로 전환 |
| 9 | 첫 부팅 후 `/`가 2 GiB로 고정 | `lsblk`에 `/dev/block/<maj>:<min>` 넘겨 실패 | `findmnt -n -o SOURCE /`로 수정 + `resize2fs /dev/mmcblk0p80` |
| 10 | 터치가 90° 시계방향으로 어긋남 | `labwc` `mapToOutput`이 `Transform: 90`을 이미 자동 적용 | 행렬을 `0 1 0 -1 0 1`이 아닌 **`-1 0 1 0 -1 1`**로 통일 |
| 11 | USB 마우스 뽑으면 터치 완전 먹통 | `mouseEmulation="yes"` + `wl_seat`에 `pointer` 미광고 | `mouseEmulation="no"`(네이티브 `wl_touch`) + `uinput` 가상 포인터 우클릭 |
| 12 | `tuigreet` 화면을 부팅 로그가 덮어씀 | `greetd`가 `vt = 1` 점유 | `vt = 7` 이동 + `[initial_session]` 자동로그인 |
| 13 | 블루투스 `hci0 DOWN` + **152초 부팅 지연** | `timeout 1` 부족 + BlueZ 5.82 `btmgmt </dev/null` 무한 행 | `: \| btmgmt` (pollable stdin) + `timeout 12` + `*[Cc]omplete*` + `rfkill unblock 0` |
| 14 | APT 서명 실패 & Firefox 인증서 경고 | PMIC RTC 초기화 + `systemd-timesyncd` 미설치 | `systemd-timesyncd` 설치 + KR/Google/Cloudflare NTP 설정 |
| 15 | `wvkbd` 업스트림 실행 즉시 크래시 | `wl_compositor` v6 하드코딩 (`labwc 0.8.3`은 v5) | `version < 6 ? version : 6` 클램프 + 2벌식 한글 패치 (`wvkbd-gta4l`) |
| 16 | Firefox YouTube 극심한 버벅임 (CPU 200%+) | AV1/VP9 SW 디코딩 + Firefox V4L2-M2M 미지원 | Firefox AV1/VP9 MSE 비활성화(H.264 강제) + `mpv`/`gta4l-play` Venus HW 디코드 |
| 17 | 패스스루 v1에서 `-537 / -910 mA` 방전 | `ICL_STATUS(0x1107)`가 부팅 13초 후 `100 mA`로 하락 | 패치 `0003`에 `CMD_ICL_OVERRIDE(0x1342)` + 5초 `ICL < 500mA` 자가복구 추가 |
| 18 | Windows PowerShell SSH로 원격 명령 시 `waybar` 중복 실행 | PS 5.1이 인용부호 안 `grep "labwc\|waybar"`의 파이프를 분리 실행 | 원격 복잡한 셸 명령은 **항상 UTF-8(BOM 없음) + Base64 인코딩**으로 전송 |

### 3.3 AI 없이 자력 포팅 실력을 키우는 추천 학습 로드맵

저장소의 파일을 아래 순서대로 직접 열어 읽고, 작은 수정 → 빌드 → SSH 플래싱을 반복하면 임베디드 리눅스 포팅 감각이 완전히 체득됩니다.

1. **1주차 — 부트 이미지 & DTB 이해**: [build-bootimg.py](debian-gta4l/scripts/build-bootimg.py)를 처음부터 끝까지 읽고, `dtc -I dtb -O dts`로 `sm6115-samsung-gta4l.dtb`를 역컴파일해 `0002` 패치(`&sdhc_1`)가 DTB에 어떻게 반영되었는지 비교해 보기.
2. **2주차 — 커널 드라이버 패치 읽기**: [0001 Himax 패치](debian-gta4l/kernel/patches/0001-Input-himax-hx83102e-spi-support-1K-header-firmware-.patch)와 [0003 PMI632 패치](debian-gta4l/kernel/patches/0003-power-supply-pmi632-chg-wdog-add-passthrough-control.patch)를 읽고, 태블릿에서 `/sys/kernel/debug/regmap/`으로 실제 PMIC 레지스터 값을 관찰해 보기.
3. **3주차 — RootFS & Systemd 부팅 흐름**: [build-rootfs-and-images.sh](debian-gta4l/scripts/build-rootfs-and-images.sh)와 `overlay/etc/systemd/system-preset/80-gta4l.preset`, `overlay/etc/udev/rules.d/` 10개 규칙이 부팅 시 어떤 순서로 깨어나는지 `systemd-analyze plot > boot.svg`로 시각화해 보기.
4. **4주차 — 직접 해보는 미니 실습**:
   - 실습 A: `build-rootfs-and-images.sh`의 `279` 모듈 개수 하드코딩을 필수 모듈 목록 검사로 고쳐 보기.
   - 실습 B: `gta4l-perf`의 초기 15회 루프 `uclamp.min` 덮어쓰기 버그(Codex 검수 2번)를 직접 수정하고 테스트해 보기.
   - 실습 C: `gta4l-charge` 임계값을 `45~55%`로 바꿔보고 4코어 부하(`stress-ng` 또는 `sha256sum`)를 걸어 배터리 전류 `0 mA`를 직접 검증해 보기.

---

## PART 4. [별개] 원샷 프롬프트 회고 & 한 번에 완성본을 얻는 최초 프롬프트

> 여기서는 앞의 학습 가이드와 별개로, **실제 3개의 대화 로그를 메타 분석**해 "왜 이렇게 긴 왕복이 생겼는가"와 "맨 처음 어떤 프롬프트를 줬다면 지금 결과물까지 최소 시행착오로 직행할 수 있었는가"를 정리합니다.

---

### 4.1 왜 실제로는 3개 세션 + 120회 이상의 대화가 필요했는가?

실제 로그를 뜯어보면, 시간과 토큰의 **70% 이상은 코딩 자체가 아니라 '뒤늦게 등장한 요구사항으로 인한 재설계·재빌드'와 '초반 검증 게이트 부재로 터진 시행착오'**에서 소모되었습니다.

| # | 실제 병목 / 재작업 원인 | 로그에서 벌어진 일 |
|---:|---|---|
| **1** | **최종 유스케이스의 순차적 등장 (Scope Creep)** | 시작 시점엔 "SM-T500에 Debian 포팅"만 제시됨 → 이후 **Docker**(Step 51) → **Labwc GUI+GPU가속**(Step 55) → **고정 IP·자동로그인·한글·Firefox·조도센서·BT GUI**(Step 587) → **멀티터치 제스처·2벌식 한글 OSK·우클릭·작업표시줄**(Step 740~850) → **24/7 홈서버 DPMS**(Step 873) → **0mA 배터리 패스스루**(Step 1016) → **극한 성능 최적화·`super` +5.2GB 확장**(Session 2)이 뒤늦게 차례로 추가됨. |
| **2** | **커널 4회 반복 빌드 & 플래싱** | `7.2.0-debian-gta4l` (Phase 2) → `perf2` v1 (3.5V 전압 실수) → `perf2` v2 (2.96V 수정) → `passthrough` v1 (100mA ICL 하락) → `passthrough` v2 (1500mA ICL 오버라이드). 요구사항이 처음부터 통합돼 있었다면 **단일 커널 설계로 1~2회 빌드**에 끝났을 작업. |
| **3** | **호스트 환경·플래싱·운영 제약 미고지** | WSL2 배포판(`<wsl-distro>`), Windows 11 24H2 RNDIS 호환 문제(→ NCM 기본값), Odin3 위치, GitHub 형상관리, 삭제 금지 시 `remove_target.md` 누적 기록, SSH 직접 `boot` 플래싱 허용 여부가 모두 중간중간 결정됨. |
| **4** | **초반 "하드웨어 실측 QA 게이트" 부재** | Phase 3~4에는 독립 QA가 없어 `dtbo` 누락(Download Mode 행), `img2simg` Odin 98% 멈춤, USB 마우스 제거 시 터치 사망(`mouseEmulation`), BlueZ 5.82 `btmgmt` 129초 부팅 지연이 실기에서 연달아 터짐. 반대로 **후반 독립 QA(Track D, Track P3, Session 3 Codex)**는 100mA ICL 붕괴, `btmgmt` 행, `commit=60` 위험, `279` vs `283` 모듈 검사 불일치를 즉시 잡아냄! |
| **5** | **"100배 최적화" 같은 추상적·과장된 목표** | 물리적 한계 대비 과도한 수치 목표가 세션 2에서 **데이터 안전을 깎는 옵션(`commit=60`, `iostats=0`, `kpti=off`)**과 **비교 조건이 섞인 벤치마크(QD1 vs QD16 4.83배, Cold vs Cached DNS 18배)**를 유발해, 세션 3에서 별도 감사·복원이 필요했음. |
| **6** | **세션 분산으로 인한 컨텍스트 단절** | Session 1 도중 별도 Session 2에서 `perf2` 커널과 `/mnt/data`를 올리고 커밋하지 않은 상태로 Session 1로 복귀해 패스스루 패치를 얹으면서, 빌드 스크립트(`build-rootfs-and-images.sh`)와 실기기 상태 사이에 작은 드리프트(`279` vs `283`, cmdline 불일치)가 생김. |
| **7** | **도구/OS 운용 마찰** | PowerShell 5.1의 SSH 따옴표 해석으로 `waybar` 중복 실행, Windows `core.fileMode=false`로 스크립트 실행권한 `0644` 누락, Orca Codex 워커 `--enter` 누락 반복. |

---

### 4.2 한 번에 현재 결과물까지 도달하는 "완벽한 최초 원샷 프롬프트"

> **현실적 전제**: 물리 기기의 버튼 조작(Download Mode 진입, U-Boot fastboot 선택, Windows UAC Odin3 실행, 화면 육안 확인)은 사람이 개입해야 하므로 "대화 1턴 무인 완료"는 물리적으로 불가능합니다. 대신 아래 프롬프트는 **설계 피벗·커널 재빌드·환경 트러블슈팅을 0에 가깝게 압축해, "정찰/백업 → 단일 통합 빌드 → 1회 플래싱 → 자동 구성 → 독립 QA 합격"의 직선 경로로 한 번에 현재 완성본까지 도달하게 만드는 원샷 명세 프롬프트**입니다.

```markdown
# 목표: Samsung Galaxy Tab A7 10.4 Wi-Fi (SM-T500 / gta4lwifi) 네이티브 Debian 13 (Trixie, arm64) 포팅 및 24/7 홈서버 + 경량 터치 데스크톱 완성

## 1. 대상 기기 및 현재 작업 환경
- **타겟 기기**: SM-T500 (`gta4lwifi`, Snapdragon 662 / SM6115, 3GB LPDDR4X, 32GB eMMC 5.1).
  - 현재 상태: 부트로더 언락, 삼성 순정 Android 12 + Magisk 루팅 완료, PC와 ADB 연결(`adb shell su` 루트 가능).
  - 현재 워크스페이스에 `pmaports-gta4l`, `u-boot-gta4l`, `OriginalOS/`(순정 펌웨어), 기판 사진 등이 준비되어 있음.
- **호스트 환경**: Windows 11 24H2 + WSL2 Ubuntu(`<wsl-distro>`) + Odin3(`<ODIN3_PATH>\Odin3_v3.14.1`).
- **최종 용도**: **24/7 상시 전원 연결 홈서버(SSH + Docker 선택 실행 + 화면 꺼짐 유지)** 겸 **필요 시 바로 쓰는 경량 한국어 터치 Wayland 데스크톱**.

## 2. 아키텍처 및 단일 통합 커널 요구사항 (커널 재빌드 최소화)
- **부팅 구조**: `Samsung ABL` → `u-boot-gta4l` → Android v2 `boot.img`(ramdisk 슬롯 `0x20000000`에 inline FIT) → `initramfs` → **네이티브 Debian 13 `systemd` (PID 1)**.
- **커널 베이스**: `linux-gta4l`의 **`gta4l-7.2-clean`** 브랜치를 기준으로, 아래 3가지 하드웨어/성능 패치와 설정을 **처음부터 하나의 커널로 통합 빌드**할 것:
  1. **패널/터치 사전 감사**: 실기기 `/proc/cmdline`의 `dsi_display0` 패널과 추출한 순정 터치 펌웨어 헤더 구조를 커널 드라이버 소스(Himax/Novatek/FocalTech)와 **플래싱 전에 대조 검증**하고, 1 KiB 맵코드 헤더 등 불일치 시 즉시 패치할 것.
  2. **eMMC 5.1 고속화**: 순정 `boot`/`dtbo`에서 추출한 정확한 SM6115 HSR 상수로 `HS400 Enhanced Strobe + CQE`를 활성화하되, **`vmmc` 레귤레이터 전압은 반드시 순정 실측값(2.960V)으로 정확히 고정**할 것.
  3. **24/7 배터리 스웰링 방지 (PMI632 0mA USB 패스스루)**: `pmi632-chg-wdog`에 writable sysfs(`charging_enabled`)를 추가해 충전 차단 시 배터리 전류 `0 mA`로 `VPH_PWR`에 직접 급전하고, 벽면 충전기(DCP/QC 등)에서 입력 전류 제한(ICL)이 100mA로 떨어지지 않도록 `1500mA` AICL + ICL override 및 5초 주기 자가복구를 포함할 것.
  4. **커널 설정**: Docker/Podman 필수 옵션(cgroup v2, overlay2, AppArmor, seccomp, netfilter legacy+nftables) 100% 통과, `HZ=300`, `PREEMPT`, `MGLRU`, `THP=madvise`, `ZRAM` (`lz4`/`zstd` + `MULTI_COMP`), `TCP BBR + FQ`, USB ConfigFS (`NCM`/`RNDIS`), 부팅 필수 드라이버는 `=y`, 펌웨어 의존 드라이버(터치·Wi-Fi·Venus·ADSP·오디오)는 `=m`.
  5. **커널 cmdline**: 초기 1회 디버깅 확인 후 최종 부트 이미지는 `quiet loglevel=3 rcupdate.rcu_expedited=1`로 정리 (근거 없는 보안/계측 해제인 `kpti=off`, `iostats=0`는 기본 비적용).

## 3. OS · 데스크톱 · 한글 · 터치 · 미디어 · 홈서버 요구사항
- **초기 접속 & 네트워크**:
  - 비상 USB 네트워크는 Windows 11 24H2 호환을 위해 **`NCM` 기본값**(`172.16.42.1/24`).
  - Wi-Fi/BT는 시리얼 기반 고정 MAC(`gta4l-bootmac`), BlueZ 5.82 `btmgmt` 비대화형 stdin 행(hang) 회피, 지정 Wi-Fi 고정 IP(`<TABLET_IP>/24`), Wi-Fi 절전 끄기(`wifi.powersave=2`), NetworkManager `dnsmasq` 로컬 DNS 캐시.
  - `systemd-timesyncd` (KR/Google/Cloudflare NTP) 기본 포함 (PMIC RTC 초기화 대응).
- **스토리지 & 메모리 최적화 (데이터 안전 우선)**:
  - 삼성 80개 GPT 파티션은 **절대 변경 금지** (Odin 순정 Android 12 복구 100% 유지).
  - `/` (`userdata`, `PARTLABEL=userdata`)는 첫 부팅 자동 확장(`resize2fs`), `ext4` 옵션은 **`noatime,lazytime,commit=5`** 유지 (`commit=60` 금지).
  - 미사용 Android `super`(`p73`, ~5.3GB)는 포맷해 `/mnt/data`로 영구 마운트(`nofail`, 예약블록 0%)하여 실사용 공간 확대 (루트 데몬 데이터와 사용자 폴더 권한 분리).
  - ZRAM **3 GiB `lz4`**, ARM64 **mTHP (`16kB~256kB=always`) + MGLRU**, eMMC 스케줄러 **`none`**, `earlyoom` 활성화, `sysctl.d` 단일 파일 통합(파일명 충돌 금지).
  - CPU/GPU/IRQ 튜닝(`gta4l-perf`): 16개 주요 GICv3 IRQ를 LITTLE CPU 1~3으로 분산 + Wi-Fi RPS, 4단계 발열 히스테리시스 자동 복구 가드(감속 중 `uclamp` 덮어쓰기 방지).
- **Wayland 데스크톱 (Labwc) & 한국어 터치 UX**:
  - `greetd` **`vt = 7`** 자동로그인(`initial_session` = `labwc` as `debian`, `tuigreet` 폴백).
  - 가로 정방향(버튼/카메라 상단, `Transform 90`, `Scale 1.5`), 백라이트 최소 바닥 `45/4095`.
  - **터치**: `labwc` `mapToOutput` 이중 회전 방지 + **USB 마우스 미연결 상태에서도 동작하는 네이티브 `wl_touch` (`mouseEmulation="no"`)** + `uinput` 가상 포인터 기반 롱프레스/2핑거 우클릭 + 3핑거 제스처(OSK 토글, 앱 런처, Alt+Tab).
  - **한국어**: `ko_KR.UTF-8` 로케일, `fonts-noto-cjk`, `fcitx5-hangul`, 2벌식 한글 화상키보드(`wvkbd-gta4l`, `wl_compositor` 버전 클램프 + `fcitx5` 동기화), Waybar(`wlr/taskbar`, `한/EN`, `BT`, 밝기, 화면 끄기, 실시간 충전 W 배지).
  - **앱 & 하드웨어 가속**: Adreno 610 Freedreno/Turnip(`VK_DRIVER_FILES`로 `llvmpipe` 제거), Venus `/dev/video0` H.264/HEVC(`mpv` `v4l2m2m-copy` + 최신 `yt-dlp` + `Deno` 래퍼 `gta4l-play`), Firefox ESR(AV1/VP9 MSE 비활성화로 H.264 강제, 저메모리 튜닝), 파일관리자/텍스트편집기/BT·오디오·네트워크 GUI, PipeWire + ALSA UCM2 `S16LE` 강제.
  - **ADSP 조도 센서(선택)**: `soc_id` 일치 확인 후 `hexagonrpcd` + `libssc`/`iio-sensor-proxy` 연동, `sleep.target` 크래시 방지 가드 포함(자동 화면 회전은 미적용).
- **24/7 홈서버 & 배터리 보호**:
  - 전원 버튼 짧게 누름/5분 유휴 시 `s2idle` 대신 **`wlopm` DPMS 화면만 소등**(SSH/서버 서비스 100% 유지).
  - `gta4l-charge` 데몬 + 30초 타이머로 **50–60% 히스테리시스 패스스루** 및 **<=15% 비상 충전 강제**.

## 4. 안전 · 형상관리 · 빌드/배포 규칙
1. **선(先) 백업 후(後) 작업**: 최초 단계에서 `efs`, `sec_efs`, `persist`, `boot`, `dtbo` 등 핵심 20개 파티션을 양측 SHA-256 검증 백업하고, 즉시 순정 복구용 `restore-stock-boot-dtbo.tar`를 먼저 생성할 것.
2. **플래싱 전략**: 최초 1회는 정식 Download Mode(`OEM LOCK: OFF`)에서 Odin으로 `boot.img` + **24 MiB all-zero `dtbo.img`**만 플래싱하고, `userdata.img`는 U-Boot `fastboot`으로 플래싱할 것. Debian 첫 부팅 이후 커널 업데이트는 **SSH에서 `mmcblk0p69` 전체 96 MiB 백업 후 `dd` + 바이트 일치 SHA-256 readback 검증**으로 진행할 것.
3. **형상관리 & 삭제 금지**: GitHub private 저장소로 마일스톤별 커밋 유지. 파일/폴더는 절대 직접 삭제하지 말고 `remove_target.md`에 경로와 이유를 누적 기록할 것.
4. **Windows/WSL 위생**: WSL 네이티브 ext4(`/root/sm-t500-build`)에서 빌드, 모든 오버레이 스크립트는 LF 정규화 + `chmod 0755` 명시(Git `core.fileMode=false` 대비), PowerShell→SSH 원격 실행은 반드시 UTF-8(no BOM) Base64 인코딩 전송. `build-rootfs-and-images.sh`와 실기기 배포 파일의 1:1 재현성(모듈 수 하드코딩 금지, `fstab`/cmdline 일치)을 항상 유지할 것.

## 5. 워크플로 & 독립 QA 게이트 (필수)
- **실행 방식**: Orca 오케스트레이션으로 병렬 작업(기본 Codex `medium`, 커널 설계/패치는 상위 모델)을 진행하되, 모든 구현 트랙 완료 후 **반드시 별도의 독립 QA 워커가 실기기 재부팅 상태에서 아래 하드웨어 실측 게이트를 모두 통과시켜야 완료로 인정**한다.
- **하드웨어 실측 합격 기준 (설정 파일 검사만으로 통과 금지)**:
  1. 콜드 부팅 `<= 30s`, `systemctl --failed == 0`, `PID 1 = systemd`, `bluetooth` `Powered: yes`.
  2. **USB 마우스 미연결 상태**에서 네이티브 터치 좌표 정확도 + 3핑거 OSK + 한글 입력 + 우클릭 동작.
  3. **동일 조건(Same-condition) 전/후 벤치마크**로 eMMC HS400ES (`vmmc == 2.960V`, `O_DIRECT` ~300 MB/s), mTHP, LZ4 ZRAM, Venus HW 디코드, Vulkan Turnip 단독 노출 확인.
  4. **PMI632 패스스루 실전 전류 검증**: `0x1042` 레지스터만 보지 말고, `ICL_STATUS == 0x1e (1500mA)` 및 **4코어 풀로드 25초 동안 `qcom-qg-battery/current_now == 0 mA` (10초 폴링 지연 고려 재측정) + `USB_IN_I` 상승**을 실측 통과할 것.
  5. 저장소 오버레이 ↔ 실기기 파일 SHA-256 1:1 일치 및 전체 이미지 재빌드 스크립트 무결성 검증.

먼저 **Phase 0(정찰·백업·펌웨어 추출) + 전체 실행 계획**부터 시작하자.
```

---

### 4.3 프롬프트 각 항목이 실제로 어떤 시행착오를 차단하는가?

| 원샷 프롬프트 항목 | 차단되는 실제 시행착오 (3개 로그 기준) |
|---|---|
| **단일 통합 커널 3대 패치 명세** (`Himax 1K` + `HS400ES 2.96V` + `PMI632 0mA & 1500mA ICL`) | 커널 4회 반복 빌드, `vmmc` 3.5V 과전압 실수, 패스스루 v1의 `-910mA` 방전 버그 |
| **비상 USB `NCM` 기본 + `timesyncd` 기본 포함** | Win11 24H2 RNDIS Code 10 (6장 스크린샷 낭비), APT 서명 실패 및 Firefox 인증서 오류 |
| **Odin은 `boot+24MiB 빈 dtbo`만, `userdata`는 `fastboot`** | Stock `dtbo` Download Mode 직행 + Odin 98% `Set Warranty Bit : Sparse` 영구 멈춤 |
| **USB 마우스 미연결 터치 QA (`mouseEmulation="no"`) + `mapToOutput` 주의** | 약 1시간 + 컨텍스트 컴팩션까지 유발한 터치 먹통/이중 회전 디버깅 루프 |
| **BlueZ 5.82 stdin 행 회피 + 콜드 부팅 `<=30s` 게이트** | `btmgmt </dev/null`로 인한 **152.4초 부팅 지연** 및 BT 3회 반복 수정 |
| **`commit=5` 고정 + 동일 조건 벤치마크 + 근거 없는 옵션 금지** | Session 2의 과장된 배율(4.83×/18×)과 `commit=60` 유실 위험 → Session 3 사후 복원 불필요 |
| **PMI632 4코어 부하 `0 mA` + `ICL_STATUS=0x1e` 실측 게이트** | `0x1042=0` 레지스터만 보고 거짓 합격(False Positive)하는 치명적 함정 원천 차단 |
| **Windows LF/`0755` + Base64 SSH + 빌드 스크립트 1:1 정합성** | `core.fileMode=false` 권한 누락, PowerShell `waybar` 중복 실행, `279` vs `283` 재빌드 실패 |
