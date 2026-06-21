# Memory Route 통합 AI 프롬프트 v0.3

> 변경 이력
>
> * v0.3
>   * 데이터 모델을 정규화(flat 배열 + id 참조) 방식으로 통일 (Space.trips 중첩 제거)
>   * timeSource 정의와 updatedAt 설명을 7장에 추가
>   * 정렬 동률(tie-breaker) 규칙 추가
>   * media에 영상(video) 예시와 필드 추가
>   * day를 capturedAt 기반 파생값으로 명시
>   * 빈 상태(empty state), 멀티 Day Trip, 미디어 개수 규칙 추가
>   * 중복되던 19·20장을 하나로 병합
>   * 해외여행과 친구/그룹 Space 확장을 고려해 Google Maps API 우선 방향으로 변경
>   * mock mapPosition은 기본 모델에서 제거하고 개발용 fallback으로만 유지
> * v0.2
>   * 초기 통합 프롬프트

너는 프론트엔드 개발자이자 UI/UX 디자이너야.

나는 가까운 사람들과의 해외여행 추억을 첫 번째 사례로 하는 **SPACE 기반 프라이빗 트래블로그 웹서비스**를 만들고 싶어.

이 프로젝트는 일반적인 여행 추천 서비스, SNS, 공개 여행 공유 플랫폼이 아니다.
핵심은 사용자가 여행 중 쌓은 짧은 추억들을 사진/영상, 메모, 시간, 위치와 함께 기록하고, 그 추억들을 두 가지 방식으로 다시 보는 것이다.

1. 시간순 Timeline Mode
2. 지도 위치 + 이동 경로 기반 Map Route Mode

첫 번째 MVP는 하나의 프라이빗 travel space를 기준으로 구현한다.
처음부터 사용자별 개인 space, 연인/친구/가족과 함께 쓰는 협업 space까지 확장 가능해야 한다.

이 웹서비스는 처음에는 가까운 사람에게 선물하는 느낌이어야 한다.
상업적인 여행 서비스처럼 보이면 안 되고, 손편지, 여행 일기장, 폴라로이드 앨범, 둘만의 지도 같은 감성적인 분위기를 목표로 한다.

---

## 1. 프로젝트 핵심 정의

프로젝트 이름은 임시로 **Memory Route**로 한다.

Memory Route는 개인 또는 함께하는 사람들과 여행의 순간을 기록하는 **SPACE 기반 프라이빗 트래블로그**다.

각 SPACE 안에서 사용자는 사진/영상 + 메모 + 시간 + 위치로 이루어진 Memory를 남길 수 있다.

기본적으로 Memory는 현재 시간과 현재 위치로 저장되며, 원하면 사용자가 직접 시간과 위치를 지정해서 중간에 삽입할 수 있다.

저장된 Memory들은 시간순 Timeline Mode와 지도 위 이동 경로 기반 Map Route Mode 두 가지 방식으로 다시 볼 수 있다.

이 프로젝트의 중심은 여행지가 아니라, **사진/영상 + 메모로 이루어진 작은 추억**이다.
그 추억을 시간순 타임라인과 지도 위 이동 경로라는 두 가지 방식으로 다시 보는 경험이 핵심이다.

---

## 2. 서비스 구조: User → Space → Trip → Memory

이 프로젝트는 처음에는 여자친구 한 명에게 보여주는 프라이빗 트래블로그로 시작한다.
하지만 장기적으로는 여러 사용자에게 제공할 수 있는 서비스로 확장할 수 있어야 한다.

따라서 프로젝트 구조는 처음부터 SPACE 기반으로 설계한다.

데이터 계층은 다음 구조를 따른다.

```txt
User
  → Space
      → Trip
          → Memory
```

### 2.1 User

서비스를 사용하는 개별 사용자다.

User는 여러 Space에 속할 수 있다.

예:

* 나
* 연인
* 친구
* 가족 구성원

### 2.2 Space

Space는 여행 추억을 담는 가장 상위의 작업 공간이다.

Notion의 workspace 또는 page처럼, 개인이 혼자 쓰는 공간도 있고 여러 명이 함께 쓰는 협업 공간도 있을 수 있다.

Space 예시:

* 나만의 여행 기록
* 우리의 해외여행
* 파리 친구 여행
* 가족 여행 아카이브
* 신혼여행 기록
* 유럽 배낭여행 기록

각 Space는 다음 중 하나의 타입을 가진다.

```txt
personal
couple
group
```

Space 타입 설명:

* personal: 개인 여행 기록 공간
* couple: 연인 또는 두 사람이 함께 쓰는 공간
* group: 친구, 가족 등 여러 명이 함께 쓰는 공간

각 Space는 여러 명의 member를 가질 수 있다.

멤버는 다음 role을 가질 수 있다.

```txt
owner
editor
viewer
```

Role 설명:

* owner: Space 생성자, 모든 권한 보유
* editor: Trip과 Memory 추가/수정 가능
* viewer: 보기만 가능

첫 번째 MVP에서는 하나의 private travel space만 사용한다.
첫 사례에 따라 couple 또는 group 타입을 선택할 수 있다.

예:

* Space 이름: 우리의 파리 여행
* Space 타입: group
* owner: 나
* viewer 또는 editor: 함께 여행한 친구

단, 데이터 구조와 컴포넌트 설계는 나중에 personal space, couple space, group space로 확장 가능해야 한다.

### 2.3 Trip

Trip은 Space 안에 속하는 하나의 여행 단위다.

예:

* 파리 봄 여행
* 도쿄 3박 4일 여행
* 유럽 배낭여행
* 서울 크리스마스 데이트

하나의 Space는 여러 Trip을 가질 수 있다.

### 2.4 Memory

Memory는 Trip 안에 속하는 가장 작은 추억 단위다.

Memory는 사진/영상 + 메모 + 시간 + 위치로 이루어진다.

하나의 Memory가 가질 수 있는 미디어는 다음 규칙을 따른다.

* 사진은 Memory당 최대 4장까지 권장한다.
* 영상은 Memory당 1개까지 권장한다.
* 사진과 영상은 한 Memory 안에 섞일 수 있다.

같은 Memory 데이터는 Timeline Mode와 Map Route Mode에서 함께 사용된다.

---

## 3. 첫 번째 MVP의 감성 방향

첫 번째 MVP의 주요 대상은 가까운 사람들과 함께한 하나의 해외여행이다.

정확히는 전체 서비스의 최종 대상이 특정 한 사람이라는 뜻이 아니라, 첫 번째로 구현할 Space가 연인 또는 친구들과 함께한 private travel space라는 뜻이다.

따라서 UX와 디자인은 대중적인 서비스보다 개인적이고 따뜻해야 한다.

사용자가 느껴야 하는 감정:

* 선물 받는 느낌
* 우리가 함께한 시간을 다시 걷는 느낌
* 사진첩을 넘기는 느낌
* 지도 위에서 우리의 발자국을 따라가는 느낌
* 짧은 메모를 읽으며 당시 감정을 다시 떠올리는 느낌

단, 장기적으로 여러 사용자에게 확장될 수 있어야 하므로 전체 구조는 서비스형 아키텍처를 고려한다.

---

## 4. 핵심 데이터 단위: Memory

이 프로젝트의 가장 중요한 데이터 단위는 Memory다.

Memory는 특정 시간, 특정 위치, 사진/영상, 짧은 메모로 이루어진 하나의 추억 조각이다.

예시:

```txt
2026.04.12 14:20
협재해수욕장

사진 3장 또는 짧은 영상 1개

"바람은 많이 불었지만, 바다 색이 진짜 예뻤던 순간."
```

즉, Memory는 다음과 같이 정의된다.

```txt
Memory = 사진/영상 + 메모 + 시간 + 위치
```

---

## 5. 핵심 보기 모드

같은 Memory 데이터를 두 가지 모드로 보여준다.

### 5.1 Timeline Mode

Timeline Mode는 추억을 시간 순서대로 보는 모드다.

필수 요소:

* Day 표시
* 날짜/시간 표시
* 장소명
* 사진 또는 짧은 영상
* 짧은 메모
* 위치 태그
* 작성자 표시
* 클릭 시 미디어 확대 보기

Day 그룹핑 규칙:

* day 값은 별도로 저장하지 않고 capturedAt과 Trip 시작일을 기준으로 계산한다.
* 여러 날에 걸친 Trip은 Day 1, Day 2처럼 날짜 구분선으로 묶어서 보여준다.
* 하루짜리 Trip은 Day 구분선을 생략할 수 있다.

빈 상태:

* Trip에 Memory가 하나도 없으면 "아직 남긴 순간이 없어요" 같은 감성적인 안내와 첫 기록을 유도하는 문구를 보여준다.

디자인 방향:

* 인스타그램 피드보다는 여행 일기장에 가까워야 한다.
* 폴라로이드 사진, 손글씨 메모, 다이어리 카드 느낌을 준다.
* 너무 복잡한 UI보다 감성적이고 읽기 쉬운 카드 구조를 사용한다.

### 5.2 Map Route Mode

Map Route Mode는 추억을 지도 위 위치와 이동 경로로 보는 모드다.

필수 요소:

* 지도 영역
* Memory 위치 마커
* 시간 순서에 따른 이동 경로 라인
* 마커 번호 또는 순서 표시
* 마커 클릭 시 해당 Memory 미리보기
* 선택된 Memory 강조
* Timeline과 같은 데이터 순서를 공유

디자인 방향:

* 실제 지도 앱처럼 딱딱하게 보이지 않아야 한다.
* Google Maps API를 사용하되, 기본 지도 위에 감성적인 카드, 마커, 경로 스타일을 덧씌운다.
* 1차 구현부터 실제 Google Map 위에 Memory 마커와 이동 경로(polyline)를 표시한다.
* 지도 SDK 로직은 TravelMap 같은 하위 컴포넌트 안에 격리해 나중에 교체 가능하게 한다.
* mapPosition: { x, y } 값은 기본 데이터 모델에서 제거하고, Google Maps API를 사용할 수 없는 개발 환경의 fallback으로만 고려한다.
* 지도 표시의 기준 좌표는 lat, lng다.

---

## 6. Memory 생성 방식

사용자는 여행 중에 짧은 추억을 추가할 수 있어야 한다.

### 6.1 기본 기록 방식: Live Memory

기본값은 실시간 기록이다.

사용 흐름:

1. 사용자가 "+ 순간 남기기" 버튼을 누른다.
2. 사진 또는 짧은 영상을 추가한다.
3. 짧은 메모를 작성한다.
4. 저장하면 현재 시간과 현재 위치가 자동 저장된다.
5. 저장된 Memory는 Timeline과 Map Route에 바로 반영된다.

기본 UX는 최대한 단순해야 한다.

여행 중에 빠르게 기록할 수 있도록 사진/영상 + 메모 + 저장 버튼 중심이어야 한다.

### 6.2 수동 삽입 방식: Manual Memory

사용자는 원하면 시간과 위치를 직접 지정할 수 있어야 한다.

필요한 이유:

* 여행 중 기록을 깜빡한 순간을 나중에 추가할 수 있어야 한다.
* 숙소에서 하루를 정리하면서 낮에 있었던 추억을 중간에 삽입할 수 있어야 한다.
* 사진은 나중에 올리더라도 실제 추억의 시간과 위치 기준으로 정렬되어야 한다.

사용 흐름:

1. "+ 순간 남기기" 버튼을 누른다.
2. 사진/영상과 메모를 입력한다.
3. "시간/위치 직접 정하기" 옵션을 연다.
4. 날짜/시간을 직접 선택한다.
5. 위치를 직접 입력하거나 선택한다.
6. 저장하면 capturedAt 기준으로 Timeline 중간에 자동 삽입된다.
7. Map Route에서도 capturedAt 기준으로 이동 경로가 다시 연결된다.

---

## 7. 시간 데이터 원칙

시간 데이터는 반드시 두 가지를 구분한다.

### 7.1 capturedAt

Memory가 실제로 발생한 시간이다.

Timeline 정렬과 Map Route 이동 경로 순서의 기준이다.

예:

* 낮 13:20에 먹은 점심을 밤 22:00에 기록했다면 capturedAt은 13:20이다.

### 7.2 createdAt

Memory를 시스템에 실제로 저장한 시간이다.

예:

* 위 점심 기록을 밤 22:00에 저장했다면 createdAt은 22:00이다.

### 7.3 updatedAt

Memory를 마지막으로 수정한 시간이다.

* 생성 시점에는 createdAt과 동일하게 둔다.
* 메모, 미디어, 시간, 위치 등이 수정될 때마다 갱신한다.

### 7.4 timeSource

capturedAt 값이 어디서 왔는지를 나타낸다.

* current: 저장 시점의 현재 시간을 그대로 사용
* manual: 사용자가 직접 시간을 지정

정렬 기준:

* Timeline Mode는 capturedAt 기준 오름차순 정렬
* Map Route Mode도 capturedAt 기준 오름차순으로 마커와 경로 연결
* capturedAt이 같으면 createdAt 오름차순을 보조 기준(tie-breaker)으로 사용한다.

---

## 8. 위치 데이터 원칙

위치 데이터는 다음 세 가지 source를 고려한다.

### 8.1 current

현재 GPS 위치를 사용한다.

브라우저 Geolocation API 또는 나중에 앱의 위치 기능을 통해 가져온다.
브라우저 Geolocation API가 직접 제공하는 핵심 값은 lat, lng다.
Google Maps는 이 lat, lng를 지도 위에 표시하고, 필요하면 나중에 Geocoding API로 주소를 보강한다.

### 8.2 manual

사용자가 직접 위치를 지정한다.

1차 구현에서는 장소명, 주소, 위도/경도를 직접 입력하는 방식이어도 된다.
장소 검색, 주소 자동완성, Reverse Geocoding은 Google Maps Platform의 Places API 또는 Geocoding API로 나중에 확장한다.

### 8.3 photo-exif

사진 파일의 EXIF 위치 정보를 사용하는 방식이다.

1차 구현에서는 제외하고, 나중에 고급 기능으로 고려한다.

위치 권한이 거부되거나 현재 위치를 가져오지 못하면 수동 위치 입력을 안내해야 한다.

---

## 9. 데이터 구조

초기 구현에서는 정적 데이터로 시작한다.

다만 장기적으로 사용자별 Space, 협업 Space, 권한, 초대 기능으로 확장될 수 있도록 구조를 잡는다.

데이터는 중첩(nested) 대신 정규화(normalized) 방식으로 둔다.

* users, spaces, trips, memories를 각각 평면(flat) 배열로 관리한다.
* 하위 항목은 상위 id를 외래키로 참조한다. (trip.spaceId, memory.tripId 등)
* 이렇게 하면 capturedAt 기준 정렬과 중간 삽입 로직이 단순해지고, 화면에서는 필요할 때 id로 묶어서 보여주면 된다.

### 9.1 User 예시

```js
const users = [
  {
    id: "user-1",
    name: "나",
    avatar: "/images/avatar-me.jpg"
  },
  {
    id: "user-2",
    name: "여행 메이트",
    avatar: "/images/avatar-friend.jpg"
  }
];
```

### 9.2 Space 예시

```js
const spaces = [
  {
    id: "space-our-trips",
    name: "우리의 파리 여행",
    type: "group",
    description: "낯선 도시에서 함께 걸었던 길과 순간들",
    coverImage: "/images/space-cover.jpg",
    createdAt: "2026-06-20T20:00:00+09:00",
    members: [
      {
        userId: "user-1",
        role: "owner"
      },
      {
        userId: "user-2",
        role: "viewer"
      }
    ]
  }
];
```

Space는 trips를 직접 내장하지 않는다. Trip은 spaceId로 Space를 참조한다.

### 9.3 Trip 예시

```js
const trips = [
  {
    id: "trip-paris-2026",
    spaceId: "space-our-trips",
    title: "파리 봄 여행",
    subtitle: "낯선 거리에서 함께 남긴 작은 순간들",
    startDate: "2026-04-12",
    endDate: "2026-04-16",
    location: "Paris, France",
    coverImage: "/images/paris-cover.jpg"
  }
];
```

Trip은 memories를 직접 내장하지 않는다. Memory는 tripId로 Trip을 참조한다.
date 문자열 대신 startDate / endDate를 두어 Day 계산과 정렬에 사용한다.

### 9.4 Memory 예시

day는 저장하지 않고 capturedAt과 Trip의 startDate로 계산하는 파생값이다.

```js
const memories = [
  {
    id: "memory-1",
    tripId: "trip-paris-2026",

    capturedAt: "2026-04-12T14:20:00+09:00",
    createdAt: "2026-04-12T14:25:13+09:00",
    updatedAt: "2026-04-12T14:25:13+09:00",

    timeSource: "current",
    locationSource: "current",

    authorId: "user-1",

    place: "Eiffel Tower",
    address: "Champ de Mars, 5 Av. Anatole France, 75007 Paris, France",
    lat: 48.8584,
    lng: 2.2945,

    media: [
      {
        id: "media-1",
        type: "photo",
        src: "/images/eiffel-tower-1.jpg",
        alt: "에펠탑 앞에서 남긴 사진",
        takenAt: "2026-04-12T14:18:00+09:00"
      },
      {
        id: "media-2",
        type: "video",
        src: "/videos/eiffel-tower-sparkle.mp4",
        poster: "/images/eiffel-tower-sparkle-poster.jpg",
        alt: "에펠탑 야경 영상",
        durationSec: 8,
        takenAt: "2026-04-12T14:19:00+09:00"
      }
    ],

    note: "낯선 도시 한가운데서 우리가 진짜 여행 중이라는 걸 실감했던 순간."
  }
];
```

media 항목 규칙:

* type은 photo 또는 video다.
* video는 poster(썸네일 이미지)와 durationSec(초 단위 길이)를 함께 둔다.

---

## 10. 권장 화면 흐름

초기에는 Space가 하나뿐이어도 된다.

하지만 UI 구조는 여러 Space로 확장 가능해야 한다.

권장 화면 흐름:

1. Intro 화면
2. Space 선택 또는 기본 Space 진입
3. Space Home 화면
4. Trip 목록
5. Trip 상세 화면
6. Timeline Mode / Map Route Mode 전환
7. Memory 추가 / 보기

첫 번째 MVP에서는 다음처럼 단순화할 수 있다.

```txt
Intro
  → Our Travel Space Home
      → Trip List
          → Trip Detail
              → Timeline Mode / Map Route Mode
```

---

## 11. 1차 MVP 범위

1차 MVP는 보여주는 기능을 중심으로 한다.

첫 번째 MVP는 하나의 private travel space만 사용한다.
Space 타입은 첫 사례에 맞춰 couple 또는 group 중 하나로 둘 수 있다.

포함:

* React + Vite 기반 프론트엔드
* 정적 데이터 기반 구현
* Space 데이터 구조
* 하나의 기본 Space: "우리의 여행"
* Space Home 화면
* 여행 1~2개 예시 데이터
* 각 여행당 4~6개 Memory
* 인트로 화면
* Trip 목록
* Trip 상세 화면
* Timeline Mode
* Map Route Mode
* 모드 전환 버튼
* Google Maps API 기반 실제 지도
* 지도 위 Memory 마커
* capturedAt 순서 기반 route polyline
* 지도 bounds 자동 맞춤
* 마커 클릭 시 Memory 선택
* Timeline 카드 클릭 또는 미디어 클릭 시 모달
* 모바일 반응형 디자인

제외:

* 실제 회원가입
* 로그인
* 초대 기능
* 권한 관리
* 여러 Space 생성 기능
* 실시간 협업
* 백엔드
* Google Places API 기반 장소 검색
* Google Geocoding API 기반 주소 자동 변환
* 실제 파일 업로드 저장
* 앱 연동
* 자동 위치 저장

---

## 12. 2차 MVP 범위

2차 MVP는 기록 추가 기능을 포함한다.

포함:

* "+ 순간 남기기" floating button
* AddMemoryModal 또는 AddMemorySheet
* 사진/영상 업로드 UI
* 메모 입력
* 현재 시간 자동 입력
* 현재 위치 가져오기 구조
* 시간/위치 직접 정하기 토글
* 날짜/시간 수동 입력
* 위치 수동 입력
* 저장 후 React state 또는 localStorage에 반영
* 저장 후 capturedAt 기준으로 Timeline/Map Route 자동 재정렬

주의:

* 실제 서버 저장은 하지 않는다.
* 파일은 우선 브라우저 미리보기 URL로 처리해도 된다.
* Geolocation API는 구조만 잡고, 실패 시 수동 입력 안내를 제공한다.

---

## 13. 3차 MVP 범위

3차 MVP는 Space 기능을 확장한다.

포함:

* 여러 Space 생성
* Space 전환
* Space 타입 선택
* personal / couple / group Space 구분
* 멤버 초대 UI mock
* owner / editor / viewer 역할 구조
* Space별 Trip 분리
* Space별 멤버 표시

제외:

* 실제 인증
* 실제 초대 링크 발송
* 실시간 협업

---

## 14. 4차 MVP 범위

4차 MVP는 실제 서비스화 단계다.

포함:

* 로그인
* 사용자별 Space 저장
* 초대 링크
* 권한 관리
* Firebase 또는 Supabase 연동
* 사진/영상 스토리지
* Google Places / Geocoding / Directions API 기반 고급 지도 기능
* PWA
* 모바일 앱 연동

---

## 15. 권장 기술 스택

초기 구현:

* React
* Vite
* JavaScript
* CSS
* Google Maps JavaScript API

권장하지 않는 것:

* 처음부터 복잡한 상태관리 라이브러리 사용 금지
* 처음부터 백엔드 사용 금지
* 처음부터 Places API, Geocoding API, Directions API까지 모두 붙이지 않기
* 처음부터 로그인 구현 금지
* 처음부터 실시간 협업 구현 금지

나중에 확장 가능:

* PWA
* Firebase 또는 Supabase
* Google Places API
* Google Geocoding API
* Google Directions API
* 사진/영상 업로드 스토리지
* React Native 또는 Flutter 앱

---

## 16. 컴포넌트 구조

권장 구조:

```txt
src/
  main.jsx
  App.jsx

  data/
    mockData.js

  components/
    IntroSection.jsx

    SpaceSwitcher.jsx
    SpaceHome.jsx
    SpaceCard.jsx
    MemberAvatars.jsx

    TripSelector.jsx
    TripCard.jsx
    TravelViewer.jsx
    ViewModeToggle.jsx

    TimelineView.jsx
    MemoryCard.jsx

    MapRouteView.jsx
    TravelMap.jsx
    RouteMarker.jsx
    RoutePolyline.jsx
    SelectedMemoryPanel.jsx

    AddMemoryButton.jsx
    AddMemoryModal.jsx
    MediaUploader.jsx
    DateTimePicker.jsx
    LocationPicker.jsx

    MediaModal.jsx

  styles/
    global.css
```

### 16.1 주요 컴포넌트 역할

App:

* 전체 앱 상태 관리
* 선택된 space 관리
* 선택된 trip 관리
* 인트로/메인 화면 전환

IntroSection:

* 감성적인 첫 화면
* 서비스 소개 문구
* 시작 버튼

SpaceSwitcher:

* 사용자가 자신이 속한 Space를 선택하거나 전환할 수 있는 UI
* 1차 MVP에서는 하나의 Space만 표시해도 됨

SpaceHome:

* 선택된 Space의 메인 화면
* Space 이름, 설명, 멤버, Trip 목록 표시

SpaceCard:

* 여러 Space를 카드 형태로 보여줄 때 사용

MemberAvatars:

* Space에 속한 멤버들의 아바타 표시
* 1차 MVP에서는 mock 데이터로 처리

TripSelector:

* 선택된 Space 안의 Trip 목록 표시

TripCard:

* Trip의 대표 이미지, 제목, 날짜, 위치, 짧은 설명 표시

TravelViewer:

* 선택된 여행 상세 화면
* viewMode 관리
* selectedMemory 관리
* Memory 추가/정렬 로직 관리

ViewModeToggle:

* "시간으로 보기" / "지도로 보기" 전환

TimelineView:

* memories를 capturedAt 기준으로 정렬하여 카드로 렌더링

MemoryCard:

* 하나의 Memory 표시
* 사진/영상, 장소, 시간, 메모, 작성자 표시
* 클릭 시 선택 또는 모달 오픈

MapRouteView:

* Google Maps 기반 지도 화면 구성
* memories를 capturedAt 기준으로 정렬
* selectedMemory 관리
* TravelMap에 지도 표시용 데이터 전달

TravelMap:

* Google Maps JavaScript API 로딩 및 지도 인스턴스 관리
* marker와 route polyline 표시
* memories의 lat/lng 기준으로 bounds 자동 맞춤
* Google Maps SDK 세부 구현을 이 컴포넌트 안에 격리

RouteMarker:

* 지도 위 Memory 마커 표시 또는 마커 렌더링 정보 제공
* 선택 상태 강조

RoutePolyline:

* capturedAt 기준으로 정렬된 Memory 좌표를 연결
* 이동 경로를 감성적인 선 스타일로 표시

SelectedMemoryPanel:

* Map Route Mode에서 선택된 Memory 요약 표시

AddMemoryButton:

* "+ 순간 남기기" 플로팅 버튼

AddMemoryModal:

* 새 Memory 생성 UI
* 현재 시간/위치 사용
* 수동 시간/위치 입력
* 저장 처리

MediaUploader:

* 사진/영상 파일 선택
* 미리보기 표시

DateTimePicker:

* 수동 날짜/시간 선택

LocationPicker:

* 현재 위치 사용 또는 직접 위치 입력

MediaModal:

* 사진/영상 확대 보기

---

## 17. 디자인 가이드

전체 분위기:

* 따뜻함
* 개인적
* 감성적
* 선물 같음
* 여행 일기장 같음
* 폴라로이드 앨범 같음
* 둘만의 지도 같음

색감:

* 아이보리
* 베이지
* 연분홍
* 하늘색
* 부드러운 초록
* 따뜻한 브라운 포인트

UI 스타일:

* 둥근 카드
* 부드러운 그림자
* 넉넉한 여백
* 큰 사진
* 짧고 읽기 쉬운 메모
* 손편지 같은 섹션 제목
* 과하지 않은 transition
* 모바일 우선 반응형

피해야 할 느낌:

* 딱딱한 관리자 페이지
* 여행사 랜딩페이지
* SNS 피드
* 지도 앱 같은 차가운 UI
* 과한 애니메이션
* 복잡한 기능 중심 UI

---

## 18. 구현 시 중요한 원칙

1. 같은 Memory 데이터를 TimelineView와 MapRouteView가 공유해야 한다.
2. Timeline과 Map Route의 정렬 기준은 항상 capturedAt이다.
3. 사용자가 나중에 과거 시간으로 Memory를 추가해도 자동으로 중간에 삽입되어야 한다.
4. 지도 경로도 capturedAt 기준으로 다시 연결되어야 한다.
5. 1차 MVP부터 Google Maps API를 사용한다.
6. lat/lng는 지도 표시와 경로 연결의 핵심 좌표다.
7. mapPosition은 기본 모델에서 사용하지 않고, 필요할 때 개발용 fallback으로만 둔다.
8. 사진/영상은 실제 파일이 없어도 placeholder로 구현 가능하다.
9. UX는 여행 중 빠르게 기록할 수 있도록 단순해야 한다.
10. 수동 시간/위치 설정은 고급 옵션처럼 숨긴다.
11. 첫 번째 MVP는 가까운 사람에게 선물하는 감성을 가져야 한다.
12. 하지만 전체 구조는 나중에 여러 사용자와 여러 Space로 확장 가능해야 한다.
13. Space, Trip, Memory의 계층을 명확히 분리한다.
14. 권한과 멤버 구조는 MVP 1에서 실제 동작하지 않아도 데이터 모델에 고려한다.
15. 데이터는 정규화(flat 배열 + id 참조)로 두고, 화면에서 필요할 때 묶어서 보여준다.
16. day는 저장하지 않고 capturedAt과 Trip startDate로 계산한다.
17. capturedAt이 같으면 createdAt을 보조 정렬 기준으로 사용한다.
18. Google Maps SDK 로직은 TravelMap 안에 격리하고, 상위 컴포넌트는 Memory 데이터만 다룬다.

---

## 19. Cursor 작업 방식

이 프롬프트를 기준으로, 바로 코드를 작성하지 말고 먼저 전체 설계만 제안해줘.
아래 항목을 포함해서 답변해줘.

1. 전체 프로젝트 구조
2. 컴포넌트별 역할
3. MVP 1, MVP 2, MVP 3, MVP 4 범위
4. Space / Trip / Memory 데이터 구조와 흐름
5. Timeline Mode와 Map Route Mode의 데이터 흐름
6. Add Memory 기능 설계
7. 상태 관리 방식
8. 구현 순서
9. 나중에 PWA, Firebase/Supabase, Google Places/Geocoding/Directions API, 모바일 앱 연동으로 확장하는 방법

그 다음 내가 승인하면 코드를 작성해줘.

코드를 작성할 때는 다음을 지켜줘.

* 컴포넌트를 명확히 분리
* CSS는 읽기 쉽게 작성
* 복잡한 라이브러리 사용 금지
* 불필요한 추상화 금지
* 모바일 반응형 고려
* 변경한 파일 목록과 각 파일 역할 설명
* 실행 방법 안내
* 다음 개선 단계 제안
