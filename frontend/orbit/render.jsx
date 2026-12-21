import { createRoot } from 'react-dom/client';
import Strands from './Strands';

let root;

function render(level) {
  root?.render(
    <Strands glass clearGlass refraction={1.15} energy={0.18} level={level} />
  );
}

window.renderOrbitStrands = (host) => {
  root ??= createRoot(host);
  render(0);
};

window.setOrbitStrandsLevel = render;

window.unmountOrbitStrands = () => {
  root?.unmount();
  root = undefined;
};
