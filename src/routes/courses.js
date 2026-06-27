import { Router } from 'express'
import { body } from 'express-validator'
import { getAll, getOne, create } from '../controllers/courseController.js'
import auth from '../middleware/auth.js'
import validate from '../middleware/validate.js'

const router = Router()

router.get('/', getAll)
router.get('/:id', getOne)

router.post(
  '/',
  auth,
  [
    body('title').trim().notEmpty().withMessage('Title is required'),
    body('description').trim().notEmpty().withMessage('Description is required'),
    body('category').trim().notEmpty().withMessage('Category is required'),
    body('level').trim().notEmpty().withMessage('Level is required'),
    body('duration').trim().notEmpty().withMessage('Duration is required'),
  ],
  validate,
  create
)

export default router
