const express = require('express');
const { requestLink, peekLink, verifyLink, verifyCode, logout, getMe, setAccent, setTheme, setOnlyNewQuestions } = require('../controllers/authController');
const { requireAuth } = require('../middleware/auth');
const { linkRequestLimit, codeCheckLimit, linkPeekLimit, linkVerifyLimit } = require('../middleware/rateLimit');

const router = express.Router();

router.post('/auth/request', linkRequestLimit, requestLink);
router.post('/auth/peek', linkPeekLimit, peekLink);
router.post('/auth/verify', linkVerifyLimit, verifyLink);
router.post('/auth/verify-code', codeCheckLimit, verifyCode);
router.post('/auth/logout', logout);
router.get('/me', requireAuth, getMe);
router.post('/me/accent', requireAuth, setAccent);
router.post('/me/theme', requireAuth, setTheme);
router.post('/me/only-new-questions', requireAuth, setOnlyNewQuestions);

module.exports = router;
