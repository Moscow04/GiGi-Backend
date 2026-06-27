import { Router } from 'express'
import { body } from 'express-validator'
import { submit } from '../controllers/contactController.js'
import validate from '../middleware/validate.js'

const router = Router()

router.post(
  '/',
  [
    body('name').trim().notEmpty().withMessage('Name is required'),
    body('email').isEmail().withMessage('Valid email is required'),
    body('message').trim().notEmpty().withMessage('Message is required'),
  ],
  validate,
  submit
)

export default router
