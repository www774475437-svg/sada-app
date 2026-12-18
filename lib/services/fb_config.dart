import 'package:firebase_core/firebase_core.dart';

// The app's own Firebase project «sada-salafia» (accounts, letters, forum), made 2026-12-18.
const _key = 'AIzaSyAioJ8V1HSH_bhn-ec1YvcIncwWGe1Op10';
const _sender = '634004699833';
const _project = 'sada-salafia';
const _bucket = '$_project.firebasestorage.app';
const fbIosClient = '634004699833-cnrlskttc3qgnr5unghfvo1and1jlaij.apps.googleusercontent.com';
const fbWebClient = '634004699833-mchuf4oa9drj1a922nklbvmc9kj26qi4.apps.googleusercontent.com';
const fbProject = _project;

const fbWeb = FirebaseOptions(
    apiKey: _key, appId: '1:634004699833:web:fdf9daa56fc411690d7968', messagingSenderId: _sender, projectId: _project, authDomain: '$_project.firebaseapp.com', storageBucket: _bucket);
const fbAndroid = FirebaseOptions(apiKey: _key, appId: '1:634004699833:android:e256e1c09d525a3b0d7968', messagingSenderId: _sender, projectId: _project, storageBucket: _bucket);
const fbIos = FirebaseOptions(
    apiKey: _key,
    appId: '1:634004699833:ios:e47e58ae1c92415a0d7968',
    messagingSenderId: _sender,
    projectId: _project,
    storageBucket: _bucket,
    iosBundleId: 'com.abualathari.sada',
    iosClientId: fbIosClient);
