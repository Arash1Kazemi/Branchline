import '@fontsource-variable/inter/index.css';
import '@fontsource/ibm-plex-mono/latin-500.css';
import './style.css';

export const metadata = {
  title: 'Branchline · Code hosting explorer',
  description: 'Explore SQL Server commit history, reviews and repository permissions.',
};
export default function Layout({ children }: { children: React.ReactNode }) {
  return (
    <html lang="en">
      <body>{children}</body>
    </html>
  );
}
