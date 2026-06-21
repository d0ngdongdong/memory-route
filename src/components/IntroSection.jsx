export default function IntroSection({ coverImage, onStart }) {
  return (
    <main className="intro" style={{ "--cover-image": `url(${coverImage})` }}>
      <div className="intro__overlay" />
      <section className="intro__card">
        <p className="eyebrow">Private travelogue</p>
        <h1>Memory Route</h1>
        <p>
          가까운 사람들과 걸었던 길, 그날의 사진과 짧은 메모를 시간과 지도 위에서
          다시 펼쳐보는 여행 일기장.
        </p>
        <button type="button" className="primary-button" onClick={onStart}>
          우리의 여행 열기
        </button>
      </section>
    </main>
  );
}
