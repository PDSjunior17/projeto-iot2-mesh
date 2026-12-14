// Configuração do aplicativo Web Firebase (projeto rede-lora, site rede-lora.web.app).
// A apiKey não é segredo: só identifica o projeto. Nunca coloque aqui a chave de conta de serviço.
// O receptor grava neste mesmo projeto (chave de serviço do rede-lora, FIREBASE_BANCO=default).
export const firebaseConfig = {
  apiKey: 'AIzaSyDJEzz9sh8rUzzfvl_3udx-XeoPNmgbsVs',
  authDomain: 'rede-lora.firebaseapp.com',
  projectId: 'rede-lora',
  storageBucket: 'rede-lora.firebasestorage.app',
  messagingSenderId: '884058422887',
  appId: '1:884058422887:web:a8690f37524b60c4cb5ec2',
};
// O banco deste projeto foi criado com o ID "default" (sem parênteses), não "(default)".
export const firestoreDatabaseId = 'default';
