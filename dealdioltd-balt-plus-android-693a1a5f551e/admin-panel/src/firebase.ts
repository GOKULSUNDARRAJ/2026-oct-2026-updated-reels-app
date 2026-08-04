import { initializeApp } from 'firebase/app';
import { getAuth } from 'firebase/auth';

const firebaseConfig = {
  apiKey: "AIzaSyAf67826QyjtzP-OQGv2pmlzPuDXtqb4-c",
  authDomain: "reels-app-b2f42.firebaseapp.com",
  projectId: "reels-app-b2f42",
  storageBucket: "reels-app-b2f42.firebasestorage.app",
  messagingSenderId: "602608475232",
  appId: "1:602608475232:android:9b31e98c3355c11c477705"
};

const app = initializeApp(firebaseConfig);
export const auth = getAuth(app);
