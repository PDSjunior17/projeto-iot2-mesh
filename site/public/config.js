// Configuração do aplicativo Web Firebase (projeto rede-lora).
// É o mesmo projeto em que o receptor grava (FIREBASE_BANCO=default no .env dele).
// A apiKey não é segredo: só identifica o projeto. Nunca coloque aqui a chave de conta de serviço.
export const firebaseConfig = {
  apiKey: "AIzaSyDFqUsye2eL0CeMVx2Y56zfxKd-14AQwqw",
  authDomain: "rede-lora-443a9.firebaseapp.com",
  projectId: "rede-lora-443a9",
  storageBucket: "rede-lora-443a9.firebasestorage.app",
  messagingSenderId: "200547499511",
  appId: "1:200547499511:web:16f074c554001accc342f2",
};
// O banco deste projeto foi criado com o ID "default" (sem parênteses), não "(default)".
export const firestoreDatabaseId = "default";
