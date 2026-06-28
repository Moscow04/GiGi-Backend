import { Router } from 'express'
import { body } from 'express-validator'
import {
  register,
  login,
  getMe,
  verifyEmail,
  resendVerification,
} from '../controllers/authController.js'
import auth from '../middleware/auth.js'
import validate from '../middleware/validate.js'

const router = Router()

router.post(
  '/register',
  [
    body('name').trim().notEmpty().withMessage('Name is required'),
    body('email').isEmail().withMessage('Valid email is required'),
    body('password').isLength({ min: 6 }).withMessage('Password must be at least 6 characters'),
  ],
  validate,
  register
)

router.post(
  '/login',
  [
    body('email').isEmail().withMessage('Valid email is required'),
    body('password').notEmpty().withMessage('Password is required'),
  ],
  validate,
  login
)

router.get('/verify-email/:token', verifyEmail)

router.post(
  '/resend-verification',
  [body('email').isEmail().withMessage('Valid email is required')],
  validate,
  resendVerification
)

router.get('/me', auth, getMe)

export default router
