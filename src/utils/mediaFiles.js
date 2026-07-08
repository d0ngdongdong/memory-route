const MAX_IMAGE_DIMENSION = 1280;
const IMAGE_QUALITY = 0.78;
export const MAX_VIDEO_BYTES = 10 * 1024 * 1024;

function readFileAsDataUrl(file) {
  return new Promise((resolve, reject) => {
    const reader = new FileReader();
    reader.onload = () => resolve(reader.result);
    reader.onerror = () => reject(new Error("파일을 읽을 수 없습니다."));
    reader.readAsDataURL(file);
  });
}

// 촬영 원본을 그대로 저장하면 localStorage 용량을 금방 넘기 때문에
// 이미지는 긴 변 기준으로 줄이고 JPEG로 재인코딩한다.
async function compressImage(file) {
  const dataUrl = await readFileAsDataUrl(file);

  return new Promise((resolve) => {
    const image = new Image();
    image.onload = () => {
      const scale = Math.min(
        1,
        MAX_IMAGE_DIMENSION / Math.max(image.naturalWidth, image.naturalHeight)
      );
      const canvas = document.createElement("canvas");
      canvas.width = Math.round(image.naturalWidth * scale);
      canvas.height = Math.round(image.naturalHeight * scale);
      canvas.getContext("2d").drawImage(image, 0, 0, canvas.width, canvas.height);
      resolve(canvas.toDataURL("image/jpeg", IMAGE_QUALITY));
    };
    image.onerror = () => resolve(dataUrl);
    image.src = dataUrl;
  });
}

// 영상 첫 프레임을 썸네일(poster)로 캡처하고 길이를 함께 읽는다.
function captureVideoMetadata(file) {
  return new Promise((resolve) => {
    const objectUrl = URL.createObjectURL(file);
    const video = document.createElement("video");
    video.muted = true;
    video.playsInline = true;
    video.preload = "auto";

    const finish = (poster, durationSec) => {
      URL.revokeObjectURL(objectUrl);
      resolve({ poster, durationSec });
    };

    video.onloadeddata = () => {
      video.currentTime = Math.min(0.1, video.duration || 0);
    };
    video.onseeked = () => {
      try {
        const scale = Math.min(1, MAX_IMAGE_DIMENSION / Math.max(video.videoWidth, video.videoHeight));
        const canvas = document.createElement("canvas");
        canvas.width = Math.round(video.videoWidth * scale);
        canvas.height = Math.round(video.videoHeight * scale);
        canvas.getContext("2d").drawImage(video, 0, 0, canvas.width, canvas.height);
        finish(canvas.toDataURL("image/jpeg", IMAGE_QUALITY), Math.round(video.duration) || undefined);
      } catch {
        finish(undefined, Math.round(video.duration) || undefined);
      }
    };
    video.onerror = () => finish(undefined, undefined);
    video.src = objectUrl;
  });
}

export async function processMediaFile(file) {
  if (file.type.startsWith("image/")) {
    return {
      type: "photo",
      src: await compressImage(file),
      fileName: file.name
    };
  }

  if (file.type.startsWith("video/")) {
    if (file.size > MAX_VIDEO_BYTES) {
      throw new Error(
        `영상이 너무 큽니다. ${Math.round(MAX_VIDEO_BYTES / 1024 / 1024)}MB 이하의 영상을 선택해주세요.`
      );
    }
    const [src, { poster, durationSec }] = await Promise.all([
      readFileAsDataUrl(file),
      captureVideoMetadata(file)
    ]);
    return { type: "video", src, poster, durationSec, fileName: file.name };
  }

  throw new Error("사진 또는 영상 파일만 첨부할 수 있습니다.");
}
