import { Strings, StringLine } from "./strings";

// Sweep a circular outline against the live polyline. A face and
// its round ends return the first contact and the normal pointing at the moving circle.
export class StringContact {
    radius: f64 = 0;
    line: StringLine? = null;
    along: f64 = 0;
    fraction: f64 = 1;
    nx: f64 = 0;
    ny: f64 = -1;

    private record(line: StringLine, along: f64, fraction: f64, nx: f64, ny: f64): void {
        this.line = line;
        this.along = along;
        this.fraction = fraction;
        this.nx = nx;
        this.ny = ny;
    }

    private end(line: StringLine, along: f64, ox: f64, oy: f64, dx: f64, dy: f64, move2: f64): void {
        let approach = ox * dx + oy * dy;
        if (approach >= 0) return;
        let gap = ox * ox + oy * oy - this.radius * this.radius;
        let discriminant = approach * approach - move2 * gap;
        if (discriminant < 0) return;
        let time = Math.max(0, (-approach - Math.sqrt(discriminant)) / move2);
        if (time > this.fraction) return;
        let nx = ox + time * dx;
        let ny = oy + time * dy;
        let length = Math.sqrt(nx * nx + ny * ny);
        if (length > 0.00001) this.record(line, along, time, nx / length, ny / length);
    }

    private face(line: StringLine, p: i32, pieces: i32, sx: f64, sy: f64,
        ox: f64, oy: f64, dx: f64, dy: f64): void {
        let length = Math.sqrt(sx * sx + sy * sy);
        if (length < 0.00001) return;
        let nx = -sy / length;
        let ny = sx / length;
        let travel = dx * nx + dy * ny;
        if (travel > 0) {
            nx = -nx;
            ny = -ny;
            travel = -travel;
        }
        let distance = ox * nx + oy * ny;
        if (travel >= -0.000001 || distance < 0) return;
        let time = Math.max(0, (this.radius - distance) / travel);
        if (time > this.fraction) return;
        let u = ((ox + dx * time) * sx + (oy + dy * time) * sy) / (length * length);
        if (u >= 0 && u <= 1) this.record(line, (<f64>(p - 1) + u) / <f64>pieces, time, nx, ny);
    }

    find(strings: Strings, drained: Array<StringLine>, separating: StringLine?,
        x: f64, y: f64, dx: f64, dy: f64): void {
        this.line = null;
        this.fraction = 1;
        let move2 = dx * dx + dy * dy;
        if (move2 < 0.00000001) return;
        let left = Math.min(x, x + dx) - this.radius;
        let right = Math.max(x, x + dx) + this.radius;
        let top = Math.min(y, y + dy) - this.radius;
        let bottom = Math.max(y, y + dy) + this.radius;
        for (let i = 0; i < strings.lines.length; i++) {
            let line = strings.lines[i];
            if (line.leaving || line == separating || drained.indexOf(line) >= 0) continue;
            let spanX = line.bx - line.ax;
            let spanY = line.by - line.ay;
            let pieces = line.awake ? line.pieces : 1;
            let ax = line.ax;
            let ay = line.ay;
            for (let p = 1; p <= pieces; p++) {
                let along = <f64>p / <f64>pieces;
                let aside = line.awake ? line.now[p] / line.length : 0;
                let bx = line.ax + spanX * along - spanY * aside;
                let by = line.ay + spanY * along + spanX * aside;
                if (left <= Math.max(ax, bx) && right >= Math.min(ax, bx) &&
                    top <= Math.max(ay, by) && bottom >= Math.min(ay, by)) {
                    this.face(line, p, pieces, bx - ax, by - ay, x - ax, y - ay, dx, dy);
                    if (p == 1) this.end(line, 0, x - ax, y - ay, dx, dy, move2);
                    this.end(line, along, x - bx, y - by, dx, dy, move2);
                }
                ax = bx;
                ay = by;
            }
        }
    }
}
