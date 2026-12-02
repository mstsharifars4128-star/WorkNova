import "./globals.css";
export const metadata = { title: "WorkNova — Find work. Build your future.", description: "A professional freelance marketplace." };
export default function RootLayout({children}:{children:React.ReactNode}) { return <html lang="en"><body>{children}</body></html>; }