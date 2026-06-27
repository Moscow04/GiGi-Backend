import { Router } from 'express'
import { body } from 'express-validator'
import { enroll, myEnrollments } from '../controllers/enrollmentController.js'
import auth from '../middleware/auth.js'
import validate from '../middleware/validate.js'

const router = Router()

router.post(
  '/',
  auth,
  [body('courseId').isInt().withMessage('Course ID is required')],
  validate,
  enroll
)

router.get('/my', auth, myEnrollments)

export default router
