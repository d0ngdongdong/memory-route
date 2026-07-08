# Memory Route

가까운 사람들과의 여행 순간을 시간(Timeline)과 지도(Map Route) 위에서 다시 보는 프라이빗 트래블로그 웹앱입니다. React + Vite 기반의 SPA이며, 데이터는 브라우저 `localStorage`에 저장됩니다(별도 백엔드 없음).

## 기술 스택

- [React](https://react.dev/) — UI
- [Vite](https://vite.dev/) — 개발 서버 / 번들러
- Google Maps JavaScript API — 지도(경로 보기, 위치 선택), Geocoding API — 좌표 → 주소 변환
- 브라우저 API — Geolocation(현재 위치), FileReader/Canvas(사진·영상 첨부 및 압축), localStorage(데이터 저장)

## 요구 사항

- Node.js 18 이상 (LTS 권장)
- npm (Node.js에 포함)
- Google Maps API 키 (선택 — 없으면 지도 대신 대체(fallback) 맵이 표시됩니다)

## 시작하기

### 1. 의존성 설치

```bash
npm install
```

### 2. 환경 변수 설정

프로젝트 루트에 `.env` 파일을 만들고 Google Maps API 키를 넣습니다. `.env.example`을 복사해서 시작하세요.

```bash
cp .env.example .env
```

```dotenv
VITE_GOOGLE_MAPS_API_KEY=발급받은_API_키
```

API 키 발급 방법:

1. [Google Cloud Console](https://console.cloud.google.com/)에서 프로젝트를 만들고 결제를 활성화합니다.
2. 아래 두 API를 사용 설정합니다.
   - **Maps JavaScript API** — 지도 렌더링(경로 보기, 위치 선택 지도)
   - **Geocoding API** — 좌표를 주소로 변환(추억 추가 시 주소 자동 입력)
3. "사용자 인증 정보"에서 API 키를 만들고, HTTP 리퍼러(웹사이트) 제한으로 배포 도메인과 `localhost`를 등록하는 것을 권장합니다.

키를 설정하지 않아도 앱은 동작하지만, 실제 지도 대신 간이 좌표 기반의 대체 맵이 표시되고 주소 자동 입력이 비활성화됩니다.

### 3. 개발 서버 실행

```bash
npm run dev
```

기본적으로 `http://localhost:5173` 에서 실행됩니다. 휴대폰 등 같은 네트워크의 다른 기기에서 접속해 테스트하려면:

```bash
npm run dev -- --host
```

> **참고 (Geolocation/카메라):** 브라우저의 위치 정보와 파일 첨부(카메라 촬영)는 보안 컨텍스트에서만 동작합니다. `localhost`는 예외적으로 허용되지만, IP 주소로 접속하는 실기기 테스트에서는 HTTPS가 필요할 수 있습니다.

## 빌드

```bash
npm run build
```

- 결과물은 `dist/` 폴더에 생성됩니다 (정적 파일: HTML/CSS/JS).
- 빌드 결과물을 로컬에서 미리 확인하려면:

```bash
npm run preview
```

환경 변수(`VITE_GOOGLE_MAPS_API_KEY`)는 **빌드 시점에** 번들에 포함되므로, 배포 환경에서는 빌드 전에 환경 변수를 설정해야 합니다.

## 배포

이 앱은 순수 정적 사이트이므로 아무 정적 호스팅에나 배포할 수 있습니다. `npm run build` 후 `dist/` 폴더만 서빙하면 됩니다.

### Vercel

1. 저장소를 Vercel에 연결합니다 (Framework Preset: **Vite** 자동 감지).
2. Build Command: `npm run build`, Output Directory: `dist`
3. 프로젝트 설정 → Environment Variables에 `VITE_GOOGLE_MAPS_API_KEY`를 추가합니다.

### Netlify

1. 저장소를 Netlify에 연결합니다.
2. Build command: `npm run build`, Publish directory: `dist`
3. Site settings → Environment variables에 `VITE_GOOGLE_MAPS_API_KEY`를 추가합니다.

### GitHub Pages

1. `vite.config.js`에 저장소 이름 기준 `base`를 설정합니다 (예: `base: "/memory-route/"`).
2. 빌드 후 `dist/`를 `gh-pages` 브랜치로 배포합니다:

```bash
npm run build
npx gh-pages -d dist
```

GitHub Actions로 자동화할 경우, 워크플로우의 빌드 스텝에 `VITE_GOOGLE_MAPS_API_KEY`를 시크릿으로 주입하세요.

### 일반 웹서버 (Nginx 등)

`dist/` 폴더를 문서 루트로 서빙하면 됩니다. 클라이언트 사이드 라우팅을 쓰지 않으므로 별도의 rewrite 설정은 필요 없습니다.

## 프로젝트 구조

```
├── index.html               # 엔트리 HTML
├── vite.config.js           # Vite 설정
├── .env.example             # 환경 변수 템플릿
└── src/
    ├── main.jsx             # React 엔트리
    ├── App.jsx              # 탭 네비게이션 및 상태 관리 루트
    ├── components/          # UI 컴포넌트
    │   ├── AddMemoryForm.jsx    # 추억 추가 (기기 사진/영상 첨부, 현재 위치 기본값)
    │   ├── LocationPickerMap.jsx# 지도에서 위치 선택 (클릭/드래그)
    │   ├── TravelMap.jsx        # 여행 경로 지도 (Google Maps + fallback)
    │   └── ...
    ├── hooks/
    │   ├── useLocalStorageState.js  # localStorage 동기화 상태
    │   └── useCurrentPosition.js    # Geolocation 현재 위치
    ├── utils/
    │   ├── googleMaps.js        # Maps JS API 로더 / 역지오코딩
    │   ├── mediaFiles.js        # 사진 압축, 영상 썸네일 추출
    │   ├── createRecords.js     # User/Trip/Memory 생성
    │   └── travelData.js        # 정렬/그룹핑/포맷 유틸
    ├── data/mockData.js     # 초기 시드 데이터
    └── styles/global.css    # 전역 스타일
```

## 알아두면 좋은 제약 사항

- **저장 용량:** 첨부한 사진/영상은 base64로 인코딩되어 `localStorage`에 저장됩니다. 브라우저별 한도(보통 약 5MB)를 넘으면 새 데이터가 영구 저장되지 않고 메모리에서만 유지됩니다. 사진은 자동으로 리사이즈/압축되며, 영상은 10MB 이하만 첨부할 수 있습니다.
- **데이터 공유 없음:** 백엔드가 없으므로 데이터는 기기(브라우저)별로 따로 저장됩니다.
- **위치 권한:** 추억 추가 시 기본 위치를 현재 기기 위치로 채우기 위해 브라우저 위치 권한을 요청합니다. 거부하면 지도를 클릭하거나 좌표를 직접 입력하면 됩니다.
