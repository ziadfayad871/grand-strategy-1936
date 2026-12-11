using System;
using System.Collections.Generic;

namespace GrandStrategy.MapPipeline
{
    /// <summary>Flat [lon,lat,lon,lat,...] ring helpers used by the map conversion.</summary>
    public static class Geometry
    {
        public static double RingArea(double[] ring)
        {
            double sum = 0;
            int n = ring.Length / 2;
            for (int i = 0, j = n - 1; i < n; j = i++)
                sum += (ring[j * 2] * ring[i * 2 + 1]) - (ring[i * 2] * ring[j * 2 + 1]);
            return Math.Abs(sum) * 0.5;
        }

        /// <summary>Douglas-Peucker on a closed ring. Keeps the ring closed (first point repeated at the end).</summary>
        public static double[] Simplify(double[] ring, double tolerance)
        {
            int n = ring.Length / 2;
            if (n < 4) return ring;
            bool closed = Math.Abs(ring[0] - ring[(n - 1) * 2]) < 1e-9 && Math.Abs(ring[1] - ring[(n - 1) * 2 + 1]) < 1e-9;
            int count = closed ? n - 1 : n;
            bool[] keep = new bool[count];
            keep[0] = true;
            keep[count - 1] = true;
            Stack<int[]> stack = new Stack<int[]>();
            stack.Push(new[] { 0, count - 1 });
            while (stack.Count > 0)
            {
                int[] range = stack.Pop();
                int first = range[0], last = range[1];
                double maxDist = -1;
                int index = -1;
                double ax = ring[first * 2], ay = ring[first * 2 + 1];
                double bx = ring[last * 2], by = ring[last * 2 + 1];
                for (int i = first + 1; i < last; i++)
                {
                    double d = PerpendicularDistance(ring[i * 2], ring[i * 2 + 1], ax, ay, bx, by);
                    if (d > maxDist) { maxDist = d; index = i; }
                }
                if (maxDist > tolerance && index > 0)
                {
                    keep[index] = true;
                    stack.Push(new[] { first, index });
                    stack.Push(new[] { index, last });
                }
            }
            List<double> result = new List<double>(count + 1);
            for (int i = 0; i < count; i++)
            {
                if (!keep[i]) continue;
                result.Add(ring[i * 2]);
                result.Add(ring[i * 2 + 1]);
            }
            if (closed && result.Count >= 2)
            {
                result.Add(result[0]);
                result.Add(result[1]);
            }
            return result.ToArray();
        }

        private static double PerpendicularDistance(double px, double py, double ax, double ay, double bx, double by)
        {
            double dx = bx - ax, dy = by - ay;
            double lengthSq = dx * dx + dy * dy;
            if (lengthSq < 1e-18) return Math.Sqrt((px - ax) * (px - ax) + (py - ay) * (py - ay));
            double t = ((px - ax) * dx + (py - ay) * dy) / lengthSq;
            if (t < 0) t = 0; else if (t > 1) t = 1;
            double cx = ax + t * dx, cy = ay + t * dy;
            return Math.Sqrt((px - cx) * (px - cx) + (py - cy) * (py - cy));
        }

        public static bool ContainsPoint(List<double[]> rings, double lon, double lat)
        {
            bool inside = false;
            for (int r = 0; r < rings.Count; r++)
            {
                double[] ring = rings[r];
                int n = ring.Length / 2;
                for (int i = 0, j = n - 1; i < n; j = i++)
                {
                    double xi = ring[i * 2], yi = ring[i * 2 + 1];
                    double xj = ring[j * 2], yj = ring[j * 2 + 1];
                    if (((yi > lat) != (yj > lat)) && (lon < (xj - xi) * (lat - yi) / (yj - yi) + xi))
                        inside = !inside;
                }
            }
            return inside;
        }
    }
}
