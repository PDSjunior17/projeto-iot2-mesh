import { firebaseConfig, firestoreDatabaseId } from './config.js';
import { initializeApp } from 'https://www.gstatic.com/firebasejs/11.0.2/firebase-app.js';
import { getAuth, onAuthStateChanged, signInWithEmailAndPassword, signOut } from 'https://www.gstatic.com/firebasejs/11.0.2/firebase-auth.js';
import {
  getFirestore, collection, doc, getDoc, onSnapshot, query, orderBy, limit, where,
  updateDoc, deleteField, Timestamp,
} from 'https://www.gstatic.com/firebasejs/11.0.2/firebase-firestore.js';

const configured = firebaseConfig.apiKey && !firebaseConfig.apiKey.startsWith('COLOQUE_') && firebaseConfig.appId && !firebaseConfig.appId.startsWith('COLOQUE_');
let auth, db;
if (configured) {
  const app = initializeApp(firebaseConfig);
  auth = getAuth(app);
  db = getFirestore(app, firestoreDatabaseId);
}
export const isFirebaseConfigured = configured;
export const authState = (callback) => configured ? onAuthStateChanged(auth, callback) : () => {};
export const login = (email, password) => signInWithEmailAndPassword(auth, email, password);
export const logout = () => signOut(auth);

export async function isAuthorized(uid) {
  const snap = await getDoc(doc(db, 'admins', uid));
  return snap.exists();
}

export function watchStations(callback, onError) {
  return onSnapshot(collection(db, 'estacoes'), snap => callback(snap.docs.map(d => ({ id: d.id, ...d.data() }))), onError);
}

// Só as leituras do período (no máximo 1500): antes pegava sempre as 1500 últimas,
// o que cortava o filtro de 7/30 dias e gastava leituras do Firestore à toa.
export function watchReadings(stationId, since, callback, onError) {
  const ref = collection(db, 'estacoes', stationId, 'leituras');
  const q = query(ref, where('recebidoEm', '>=', Timestamp.fromDate(since)), orderBy('recebidoEm', 'desc'), limit(1500));
  return onSnapshot(q, snap => callback(snap.docs.map(d => ({ id: d.id, ...d.data() }))), onError);
}

// O site só pode mudar `nome` e `limites` (ver firestore.rules). O resto é do receptor.
export function saveStationConfig(stationId, { nome, limites }) {
  return updateDoc(doc(db, 'estacoes', stationId), {
    nome: nome ? nome : deleteField(),
    limites: limites && Object.keys(limites).length ? limites : deleteField(),
  });
}
