import pool from '../config/database.js'

export async function enroll(req, res) {
  const { courseId } = req.body
  const userId = req.user.id

  try {
    const existing = await pool.query(
      'SELECT id FROM enrollments WHERE user_id = $1 AND course_id = $2',
      [userId, courseId]
    )
    if (existing.rows.length > 0)
      return res.status(400).json({ error: 'Already enrolled in this course' })

    const result = await pool.query(
      'INSERT INTO enrollments (user_id, course_id) VALUES ($1, $2) RETURNING *',
      [userId, courseId]
    )

    res.status(201).json({ enrollment: result.rows[0] })
  } catch (err) {
    console.error('Enroll error:', err)
    res.status(500).json({ error: 'Server error' })
  }
}

export async function myEnrollments(req, res) {
  const userId = req.user.id

  try {
    const result = await pool.query(
      `SELECT e.id, e.progress, e.created_at, c.id as course_id, c.title, c.description, c.category, c.level, c.duration
       FROM enrollments e
       JOIN courses c ON e.course_id = c.id
       WHERE e.user_id = $1
       ORDER BY e.created_at DESC`,
      [userId]
    )

    res.json({ enrollments: result.rows })
  } catch (err) {
    console.error('My enrollments error:', err)
    res.status(500).json({ error: 'Server error' })
  }
}
