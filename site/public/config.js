// Configuração do aplicativo web do Firebase. Não é segredo: ela só identifica o projeto.
// Quem protege os dados são as regras do Firestore (firestore.rules) e o login.
export const firebaseConfig = {
  apiKey: 'AIzaSyDJEzz9sh8rUzzfvl_3udx-XeoPNmgbsVs',
  authDomain: 'rede-lora.firebaseapp.com',
  projectId: 'rede-lora',
  storageBucket: 'rede-lora.firebasestorage.app',
  messagingSenderId: '884058422887',
  appId: '1:884058422887:web:a8690f37524b60c4cb5ec2',
};

// ID do banco Firestore, como aparece no console (o padrão do Firebase seria '(default)').
export const idDoBanco = 'default';

export const VERSAO_SDK = '11.10.0';
