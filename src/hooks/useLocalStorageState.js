import { useEffect, useState } from "react";

export default function useLocalStorageState(key, initialValue) {
  const [value, setValue] = useState(() => {
    try {
      const savedValue = window.localStorage.getItem(key);
      return savedValue ? JSON.parse(savedValue) : initialValue;
    } catch {
      return initialValue;
    }
  });

  useEffect(() => {
    try {
      window.localStorage.setItem(key, JSON.stringify(value));
    } catch (error) {
      // 첨부한 미디어(base64) 때문에 저장소 용량을 초과할 수 있다.
      // 앱이 죽지 않게 하고, 데이터는 메모리에서만 유지한다.
      console.warn(`localStorage 저장 실패 (${key})`, error);
    }
  }, [key, value]);

  return [value, setValue];
}
