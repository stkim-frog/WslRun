import { OnelineClient } from "./oneline-client";

export const metadata = { title: "한줄초대장" };

export default function OnelinePage() {
  return (
    <main className="mx-auto flex w-full max-w-md flex-1 flex-col px-2 pt-6 pb-10">
      <OnelineClient />
    </main>
  );
}
