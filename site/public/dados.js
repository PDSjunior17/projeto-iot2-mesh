// Camada de dados: Firebase de verdade ou, com ?demo no endereço, dados inventados
// (para ver o painel sem login nem placas).
import { firebaseConfig, idDoBanco, VERSAO_SDK } from './config.js';

const CDN = `https://www.gstatic.com/firebasejs/${VERSAO_SDK}`;

export const modoDemo = new URLSearchParams(location.search).has('demo');

/** Converte o documento de uma estação do Firestore para o formato do painel. */
function estacaoDe(doc) {
  const d = doc.data();
  return {
    id: doc.id,
    nome: d.nome || '',
    ultima: d.ultima || {},
    ultimaEm: d.ultimaEm?.toDate?.() ?? null,
    vistoEm: d.vistoEm?.toDate?.() ?? null,
  };
}

async function abrirFirebase() {
  const [{ initializeApp }, auth, fs] = await Promise.all([
    import(`${CDN}/firebase-app.js`),
    import(`${CDN}/firebase-auth.js`),
    import(`${CDN}/firebase-firestore.js`),
  ]);
  const app = initializeApp(firebaseConfig);
  const a = auth.getAuth(app);
  const db = fs.getFirestore(app, idDoBanco);
  return {
    aoMudarUsuario: (cb) => auth.onAuthStateChanged(a, (u) => cb(u ? { email: u.email } : null)),
    entrar: (email, senha) => auth.signInWithEmailAndPassword(a, email, senha),
    sair: () => auth.signOut(a),
    ouvirEstacoes(cb, erro) {
      return fs.onSnapshot(fs.collection(db, 'estacoes'), (s) => cb(s.docs.map(estacaoDe)), erro);
    },
    ouvirLeituras(id, desde, cb, erro) {
      const q = fs.query(
        fs.collection(db, 'estacoes', id, 'leituras'),
        fs.where('recebidoEm', '>=', desde),
        fs.orderBy('recebidoEm', 'desc'),
        fs.limit(1500),
      );
      return fs.onSnapshot(q, (s) => {
        const pontos = s.docs
          .map((doc) => ({ t: doc.data().recebidoEm?.toDate?.()?.getTime(), valores: doc.data().valores || {} }))
          .filter((p) => p.t)
          .reverse();
        cb(pontos);
      }, erro);
    },
  };
}

// ---------- Demonstração ----------
function abrirDemo() {
  const agora = Date.now();
  const ondas = (t, base, amp, periodoH, fase) => base + amp * Math.sin((2 * Math.PI * (t / 3600000)) / periodoH + fase);
  const estacoes = [
    { id: '000000E5', nome: 'Estação do pátio', passo: 5, bat: true },
    { id: '000000B7', nome: 'Estufa', passo: 10, bat: false },
    { id: '0000A1C3', nome: '', passo: 5, bat: true, parouHa: 3 * 3600000 },
  ];
  const leituras = new Map();
  for (const e of estacoes) {
    const fim = agora - (e.parouHa || 0);
    const lista = [];
    for (let t = agora - 30 * 86400000; t <= fim; t += e.passo * 60000 * (t < agora - 2 * 86400000 ? 12 : 1)) {
      if (t > agora - 20 * 3600000 && t < agora - 18 * 3600000 && e.id === '000000E5') continue; // lacuna
      const valores = {
        T: Math.round(ondas(t, 24, 6, 24, e.id.charCodeAt(7)) * 10) / 10,
        U: Math.round(ondas(t, 62, 18, 24, 2 + e.id.charCodeAt(7)) * 10) / 10,
      };
      if (e.bat) valores.bat = Math.round(100 - ((t - (agora - 30 * 86400000)) / (30 * 86400000)) * 56);
      lista.push({ t, valores });
    }
    leituras.set(e.id, lista);
  }
  const resumo = () => estacoes.map((e) => {
    const l = leituras.get(e.id).at(-1);
    return { id: e.id, nome: e.nome, ultima: l.valores, ultimaEm: new Date(l.t), vistoEm: new Date(l.t) };
  });
  return {
    aoMudarUsuario: (cb) => setTimeout(() => cb({ email: 'demonstração' }), 0),
    entrar: async () => {},
    sair: async () => { location.search = ''; },
    ouvirEstacoes(cb) { setTimeout(() => cb(resumo()), 150); return () => {}; },
    ouvirLeituras(id, desde, cb) {
      setTimeout(() => cb(leituras.get(id).filter((p) => p.t >= desde.getTime()).slice(-1500)), 200);
      return () => {};
    },
  };
}

export const abrir = () => (modoDemo ? abrirDemo() : abrirFirebase());
