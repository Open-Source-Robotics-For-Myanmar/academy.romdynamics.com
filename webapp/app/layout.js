import './style.css';
export const metadata = { title: 'ROM Dynamics Academy', description: 'Robotics learning with ROM Dynamics' };
export default function Layout({ children }) {
  return <html lang="my"><body>{children}</body></html>;
}
